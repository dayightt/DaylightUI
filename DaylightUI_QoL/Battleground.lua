-- Battleground timers. In Alterac Valley and Arathi Basin a strip under the
-- game's score shows each base being taken by its short name, in its
-- owner's color, and a line under it in the taker's color fills up until the
-- base falls.
-- Arathi Basin also says which side reaches the score first and when.
-- Shift-click a base to tell the team in instance chat.
--
-- The game tells addons only that a base's map icon changed (AREA_POIS_UPDATED,
-- which doesn't always come, so the map is also read again while bases are taken):
-- an icon for "being taken" starts the countdown. The capture times were
-- measured on Forever: 61 s in Arathi Basin, 301 s in Alterac Valley. If the
-- game ever gives a base's seconds left (GetAreaPOISecondsLeft), those win.
-- After a /reload in the middle of a capture the start is unknown, so the
-- countdown starts over from the full time.

local _, ns = ...
local DUI = DaylightUI
local Style, Motion = DUI.Style, DUI.Motion
local L = DUI.L

local Bg = {}
ns.Battleground = Bg
ns.features = ns.features or {}
-- Its maps, bases and capture times are WoW: Forever's, and its start countdown would
-- cover retail's own, so nothing here starts on retail.
if not DUI.IS_RETAIL then ns.features[#ns.features + 1] = Bg end

-- Instance id -> the map its bases sit on, the capture time and the kind.
Bg.MAPS = {
    [30] = { map = 1459, cap = 301, kind = "av" },   -- Alterac Valley
    [529] = { map = 1461, cap = 61, kind = "ab" },   -- Arathi Basin
}
Bg.SCORE_WIDGET = 7467     -- Arathi Basin's score bars on Forever
-- Points a second by bases held (0 to 5), the classic Arathi Basin rates.
Bg.AB_RATE = { 0, 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 }

Bg.WIDTH = 200
Bg.CHIP = 32               -- a chip's height in the strip
Bg.CHIP_W = 46             -- and its width: wide enough to read its capture line at a glance
Bg.SECS_PAD = 4            -- the chip's icon and seconds from its sides
Bg.NAME_GAP = 2            -- between a chip and its short name under it
Bg.GAP = 4
Bg.BAR_H = 18              -- the start countdown's bar
Bg.CUT = 7                 -- its angled right end
Bg.SIDE_W = 240            -- both halves of the side summary together
Bg.SIDE_H = 24
Bg.SIDE_CUT = 8            -- the slant where the halves meet
Bg.SIDE_OVERLAP = 4        -- how far the halves tuck into each other: a seam of SIDE_CUT minus this
Bg.PART_GAP = 0.6          -- between a half's two parts, in its text's heights
Bg.HIT_PAD = 3             -- a part's hover reaches this far past its text
Bg.TOWERS = 4              -- each side's towers in Alterac Valley
Bg.DRAIN = 4               -- a chip's capture line
Bg.ICON = 0.7              -- the icon's share of a chip's height
Bg.WIN_GAP = 6
Bg.SAY_GAP = 5             -- the same base is said at most once in this many seconds
Bg.RECHECK = 1             -- the map is read again this often while a base is being taken
Bg.LATE = 10               -- a base still being taken this long after its count ran out counts again
Bg.ASK_DELAY = 2           -- after the loading screen, before asking
-- The start countdown: a bar until the last seconds, then big numbers, and a
-- burst of light as the last one goes. The game's own goes to alpha 0 meanwhile
-- (its sounds stay).
Bg.START_BIG = 11          -- big numbers from here, where the game switches too
Bg.COUNT_SIZE = 64         -- the big numbers (display art, like the pull timer's)
Bg.ACCENT_FROM = 3         -- the last seconds in the accent
Bg.BURST = 2.2             -- how large the last number swells as it goes
Bg.BURST_SWELL = 0.6       -- the share of the swell before the fade starts
Bg.RING_FROM = 0.5         -- the ring's size at the start of the burst, in numbers' heights
Bg.RING_TO = 4             -- and at its end
Bg.COUNT_MOVER = "qol.bgcount"
Bg.RING_ART = DUI.MEDIA .. "scene-ring.png"
Bg.GLOW_ART = DUI.MEDIA .. "char-glow.png"
Bg.MOVER = "qol.bg"
Bg.TEST_PART = "bgtimers"
-- One white shape per kind of base, eight 64 px cells across (make_bg_icons.py).
Bg.ICON_ART = DUI.MEDIA .. "bg-bases.png"
Bg.ICON_CELL = { tower = 0, gy = 1, mine = 2, lumber = 3, smith = 4, farm = 5, stables = 6 }
Bg.ICON_CELLS = 8
Bg.FLOOR = 0.7             -- the holder's glow rises this share of a chip's height
Bg.FLOOR_ALPHA = 0.45      -- and is this strong at the floor

-- The short names battleground players use, by the bases' English names.
-- Any other name (another language, a base not listed) gets its words'
-- first letters.
Bg.SHORT = {
    ["Stables"] = "ST", ["Lumber Mill"] = "LM", ["Blacksmith"] = "BS", ["Gold Mine"] = "GM", ["Farm"] = "FM",
    ["Dun Baldar North Bunker"] = "DBN", ["Dun Baldar South Bunker"] = "DBS", ["Icewing Bunker"] = "IW",
    ["Stonehearth Bunker"] = "SHB", ["Iceblood Tower"] = "IBT", ["Tower Point"] = "TP",
    ["East Frostwolf Tower"] = "EFW", ["West Frostwolf Tower"] = "WFW",
    ["Stormpike Aid Station"] = "AID", ["Stormpike Graveyard"] = "SP", ["Stonehearth Graveyard"] = "SH",
    ["Snowfall Graveyard"] = "SF", ["Iceblood Graveyard"] = "IB", ["Frostwolf Graveyard"] = "FW",
    ["Frostwolf Relief Hut"] = "HUT", ["Irondeep Mine"] = "ID", ["Coldtooth Mine"] = "CT",
}

function Bg.Short(name)
    if type(name) ~= "string" then return "" end
    local short = Bg.SHORT[name]
    if short then return short end
    local out = {}
    for word in name:gmatch("[^%s%-]+") do
        local first = word:match("^[%z\1-\127\194-\244][\128-\191]*")
        if first then out[#out + 1] = first:upper() end
        if #out == 3 then break end
    end
    return table.concat(out)
end

local ALLY, HORDE = "Alliance", "Horde"
local KEY = { [ALLY] = "BG_ALLIANCE", [HORDE] = "BG_HORDE" }
local OTHER = { [ALLY] = HORDE, [HORDE] = ALLY }

-- Map icon -> who holds the base or who is taking it, by the retail icon
-- numbers Forever uses. Towers and bunkers sit on Alterac's first row.
Bg.STATE = {}
local function states(takenByAlly, ally, takenByHorde, horde, row, kind)
    Bg.STATE[takenByAlly] = { taker = ALLY, row = row, kind = kind }
    Bg.STATE[ally] = { owner = ALLY, row = row, kind = kind }
    Bg.STATE[takenByHorde] = { taker = HORDE, row = row, kind = kind }
    Bg.STATE[horde] = { owner = HORDE, row = row, kind = kind }
end
states(4, 15, 14, 13, 2, "gy")       -- graveyards
states(9, 11, 12, 10, 1, "tower")    -- towers and bunkers
states(17, 18, 19, 20, 2, "mine")
states(22, 23, 24, 25, 2, "lumber")
states(27, 28, 29, 30, 2, "smith")
states(32, 33, 34, 35, 2, "farm")
states(37, 38, 39, 40, 2, "stables")

local mod, holder
local here              -- Bg.MAPS entry while inside one
local bases = {}        -- poi id -> base
local said = {}         -- poi id -> GetTime() it was last said in chat
local score             -- { max, ally, horde, at } from the score widget
local sample            -- the test mode sample's bases, while it shows
local start             -- { endAt, total } while the start countdown runs
local count             -- the big numbers' frame
local veiled = {}       -- the game's countdown frames set to alpha 0
local startBar, barWanted   -- the start countdown's bar, defined with the countdown below
local isSecret = DUI.IsSecret

local function db(key) return mod and mod.db and mod.db[key] end
local function enabled() return db("bgTimers") == true end
-- A piece's own switch: on unless switched off.
local function on(key) return db(key) ~= false end
-- A size setting, or the shipped size when it's missing.
local function sized(key, fallback)
    local v = db(key)
    return type(v) == "number" and v or fallback
end
local function textSize() return sized("bgTextSize", Style.SIZE.small) end
local function chipTextSize() return sized("bgChipTextSize", Style.SIZE.tiny) end
local function countSize() return sized("bgCountSize", Bg.COUNT_SIZE) end

local function plainNumber(v)
    return type(v) == "number" and not isSecret(v) and v or nil
end

local function sideName(side)
    if side == ALLY then return FACTION_ALLIANCE or L["Alliance"] end
    return FACTION_HORDE or L["Horde"]
end

local function whole(secs) return math.max(0, math.ceil(secs - 0.001)) end

local function clock(secs)
    secs = whole(secs)
    return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end

local function left(b, now)
    return b.endsAt and math.max(0, b.endsAt - (now or GetTime())) or nil
end

-- ---------------------------------------------------------------------
-- Reading the map
-- ---------------------------------------------------------------------

local function secondsLeft(id)
    local fn = C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOISecondsLeft
    if type(fn) ~= "function" then return nil end
    local v = plainNumber(fn(id))
    return v and v > 0 and v or nil
end

-- Captures under way are kept in the character's saved data with their end
-- on the wall clock, so a /reload picks each one up where it was. Only for
-- the same battleground, the same icon (the same side taking it) and a
-- capture not yet over.
local function saved()
    local c = DUI.DB.Character()
    local t = c.bgCaptures
    if type(t) ~= "table" or t.instance ~= here.instance or type(t.bases) ~= "table" then return nil end
    return t.bases
end

local function keptLeft(id, tex)
    local list = saved()
    local k = list and list[id]
    if type(k) ~= "table" or k.tex ~= tex or type(k.wall) ~= "number" then return nil end
    local l = k.wall - time()
    if l <= 0 or l > here.cap then return nil end
    return l
end

-- Bases the map hasn't reported yet (right after a /reload it can be empty
-- for a moment) keep what was saved, until it runs out.
local function remember()
    if not here then return end
    local now, wall, list = GetTime(), time(), {}
    for id, k in pairs(saved() or {}) do
        if not bases[id] and type(k) == "table" and type(k.wall) == "number" and k.wall > wall then list[id] = k end
    end
    for id, b in pairs(bases) do
        if b.endsAt and b.endsAt > now then list[id] = { tex = b.tex, wall = wall + (b.endsAt - now) } end
    end
    DUI.DB.Character().bgCaptures = { instance = here.instance, bases = list }
end

local function forget()
    DUI.DB.Character().bgCaptures = nil
end

local function read()
    if not (here and C_AreaPoiInfo) then return end
    local ids = C_AreaPoiInfo.GetAreaPOIForMap(here.map)
    if type(ids) ~= "table" then return end
    local now, seen = GetTime(), {}
    for _, id in ipairs(ids) do
        local info = plainNumber(id) and C_AreaPoiInfo.GetAreaPOIInfo(here.map, id)
        if type(info) == "table" and type(info.name) == "string" and not isSecret(info.name) then
            seen[id] = true
            local b = bases[id]
            if not b then
                b = { id = id, row = here.kind == "ab" and 1 or 2 }
                bases[id] = b
            end
            b.name = info.name
            local pos = info.position
            if type(pos) == "table" then
                b.x, b.y = plainNumber(pos.x) or 0, plainNumber(pos.y) or 0
            end
            local tex = plainNumber(info.textureIndex)
            if b.tex ~= tex or b.tex == nil then
                b.tex = tex
                local st = tex and Bg.STATE[tex]
                if st and here.kind == "av" then b.row = st.row end
                -- What it is and whose tower it is outlive the icon: a burned
                -- tower shows rubble, which says neither.
                if st and st.kind then b.kind = st.kind end
                if st and st.kind == "tower" then b.towerSide = st.owner or OTHER[st.taker] end
                if st and st.taker then
                    -- A new assault, or the other side taking it back: a fresh count.
                    if b.taker ~= st.taker then
                        b.taker = st.taker
                        local exact = secondsLeft(id)
                        b.total = exact or here.cap
                        b.endsAt = now + (exact or keptLeft(id, tex) or here.cap)
                    end
                else
                    b.taker, b.total, b.endsAt = nil, nil, nil
                    b.owner = st and st.owner or nil
                end
            elseif b.taker and b.endsAt and now - b.endsAt > Bg.LATE then
                -- Still being taken well after the count ran out: the base was
                -- defended and assaulted again between two reads of the map (or
                -- the game's seconds were left over from the first assault). When
                -- that assault started is unknown, so it counts again from the full
                -- time, like a capture picked up after a /reload.
                local exact = secondsLeft(id)
                b.total = exact or here.cap
                b.endsAt = now + b.total
            end
        end
    end
    for id in pairs(bases) do
        if not seen[id] then bases[id] = nil end
    end
    remember()
end

-- Every base, Alterac's towers first, then west to east.
function Bg.Bases()
    local out = {}
    for _, b in pairs(sample and sample.bases or bases) do out[#out + 1] = b end
    table.sort(out, function(a, b)
        if a.row ~= b.row then return a.row < b.row end
        if (a.x or 0) ~= (b.x or 0) then return (a.x or 0) < (b.x or 0) end
        return a.id < b.id
    end)
    return out
end

local function held(side)
    local n = 0
    for _, b in pairs(sample and sample.bases or bases) do
        if b.owner == side and not b.taker then n = n + 1 end
    end
    return n
end

-- What each side has, for its half of the summary. Alterac Valley: towers
-- still standing (under attack counts; one being taken by the Alliance is a
-- Horde tower) and graveyards held (an assaulted one is still its holder's
-- until it falls). Arathi Basin: bases held, which are what score.
function Bg.Sides()
    local list = sample and sample.bases or bases
    if not (sample or here) then return nil end
    if sample or here.kind == "ab" then
        return { [ALLY] = { bases = held(ALLY) }, [HORDE] = { bases = held(HORDE) } }
    end
    local out = { [ALLY] = { towers = 0, gy = 0 }, [HORDE] = { towers = 0, gy = 0 } }
    for _, b in pairs(list) do
        local st = b.tex and Bg.STATE[b.tex]
        if st and st.kind == "tower" then
            local side = st.owner or OTHER[st.taker]
            out[side].towers = out[side].towers + 1
        elseif st and st.kind == "gy" then
            local side = st.owner or b.owner
            if side then out[side].gy = out[side].gy + 1 end
        end
    end
    return out
end

-- One side's towers, graveyards or bases for its hover, in map order: each
-- { name, state, secs } where state is "standing", "held", "attack" (the other
-- side is taking it), "taking" (this side is taking it) or "destroyed".
function Bg.Breakdown(side, what)
    local now, out = GetTime(), {}
    for _, b in ipairs(Bg.Bases()) do
        local st = b.tex and Bg.STATE[b.tex]
        local state
        if what == "towers" then
            if b.kind == "tower" and b.towerSide == side then
                state = not st and "destroyed" or st.taker and "attack" or "standing"
            end
        elseif what == "bases" or b.kind == "gy" then
            if b.taker == side then
                state = "taking"
            elseif b.taker and b.owner == side then
                state = "attack"
            elseif not b.taker and b.owner == side then
                state = "held"
            end
        end
        if state then
            out[#out + 1] = { name = b.name, state = state, secs = b.taker and (left(b, now) or 0) or nil }
        end
    end
    return out
end

local function readScore()
    score = nil
    if not (here and here.kind == "ab" and C_UIWidgetManager) then return end
    local fn = C_UIWidgetManager.GetDoubleStatusBarWidgetVisualizationInfo
    local info = type(fn) == "function" and fn(Bg.SCORE_WIDGET)
    if type(info) ~= "table" then return end
    local max, a, h = plainNumber(info.leftBarMax), plainNumber(info.leftBarValue), plainNumber(info.rightBarValue)
    if not (max and a and h) or max <= 0 then return end
    score = { max = max, [ALLY] = a, [HORDE] = h, at = GetTime() }
end

local function timeToWin(side, now)
    local rate = Bg.AB_RATE[held(side) + 1] or 0
    if rate <= 0 then return math.huge end
    return (score.max - score[side]) / rate - (now - score.at)
end

-- Arathi Basin: the side that reaches the score first at the bases held now,
-- and the seconds until then. nil for a tie or when nothing can be read.
function Bg.Win(now)
    if sample then return sample.win, sample.winLeft end
    if not score then return nil end
    now = now or GetTime()
    local a, h = timeToWin(ALLY, now), timeToWin(HORDE, now)
    if a == h or (a == math.huge and h == math.huge) then return nil end
    if a < h then return ALLY, math.max(0, a) end
    return HORDE, math.max(0, h)
end

-- ---------------------------------------------------------------------
-- Telling the team
-- ---------------------------------------------------------------------

function Bg.Line(b)
    if b.taker then
        return string.format(L["%s: %s takes it in %s"], b.name, sideName(b.taker), clock(left(b) or 0))
    elseif b.owner then
        return string.format(L["%s: held by %s"], b.name, sideName(b.owner))
    end
    return string.format(L["%s: nobody holds it"], b.name)
end

-- What a Shift-click on a base says: the /i macro line that tells the team, at
-- most once per base per Bg.SAY_GAP. Chat lockdown holds for a whole battleground
-- and refuses a send from addon code, so the line only goes out through the
-- secure button below. It goes out with a chat box open too: a line put in the box
-- then would have the game refuse the player's whole message. Out of a lockdown
-- an open box takes it like any Shift-clicked link (nil back).
function Bg.Say(b)
    if not (b and b.name) or sample then return end
    if not DUI.Pad.Lockdown() and DUI.InsertLink(Bg.Line(b)) then return end
    local now = GetTime()
    if said[b.id] and now - said[b.id] < Bg.SAY_GAP then return end
    said[b.id] = now
    return (_G.SLASH_INSTANCE_CHAT1 or "/i") .. " " .. Bg.Line(b)
end

-- The secure button laid over a chip while Shift is held, so the click runs
-- the line as the player's own macro. It is protected: it only moves out of a
-- fight, and leaves before one starts so the strip stays free to move.
local sayButton, overChip
local hover, unhover

local function sayOff(enteringCombat)
    if not sayButton or (InCombatLockdown() and not enteringCombat) then return end
    sayButton.chip = nil
    sayButton:SetAttribute("macrotext", nil)
    sayButton:Hide()
    sayButton:ClearAllPoints()
end

local function makeSayButton()
    if sayButton then return sayButton end
    local btn = CreateFrame("Button", "DaylightUIBgSay", UIParent, "SecureActionButtonTemplate")
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("type", "macro")
    btn:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        local chip = self.chip
        local text = chip and chip:IsShown() and IsShiftKeyDown() and Bg.Say(chip.base) or nil
        self:SetAttribute("macrotext", text)
    end)
    btn:SetScript("PostClick", function(self)
        if not InCombatLockdown() then self:SetAttribute("macrotext", nil) end
    end)
    -- The chip's tooltip stays up while the pointer is on this instead.
    btn:SetScript("OnEnter", function(self)
        if self.chip then hover(self.chip) end
    end)
    btn:SetScript("OnLeave", function(self)
        local chip = self.chip
        sayOff()
        unhover()
        if chip and chip:IsShown() and chip:IsMouseOver() then
            overChip = chip
            hover(chip)
        else
            overChip = nil
        end
    end)
    btn:Hide()
    sayButton = btn
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function() sayOff(true) end)
    return btn
end

local function sayOver(chip)
    if InCombatLockdown() or not IsShiftKeyDown() or not (chip and chip.base and chip:IsShown()) then return end
    local btn = makeSayButton()
    if btn.chip == chip and btn:IsShown() then return end
    btn.chip = chip
    btn:ClearAllPoints()
    btn:SetAllPoints(chip)
    btn:SetFrameStrata(chip:GetFrameStrata())
    btn:SetFrameLevel(chip:GetFrameLevel() + 5)
    btn:Show()
end

-- Shift pressed or let go with the pointer on a chip.
local function onModifier()
    if IsShiftKeyDown() then
        if overChip then sayOver(overChip) end
    elseif sayButton and sayButton:IsShown() then
        sayOff()
    end
end
if not DUI.IS_RETAIL then DUI.RegisterEvent("MODIFIER_STATE_CHANGED", onModifier) end

-- The chip's own click: the secure button takes Shift-clicks outside a fight,
-- so this one is a fight's, where it fills an open chat box or says what to do.
local function clicked(self, button)
    if button ~= "LeftButton" or not IsShiftKeyDown() then return end
    local b = self.base
    if not (b and b.name) or sample then return end
    if InCombatLockdown() and DUI.Pad.Lockdown() then
        DUI.ShowError(L["Shift-click it after the fight to tell your team."])
        return
    end
    if DUI.InsertLink(Bg.Line(b)) then return end
    if InCombatLockdown() then
        DUI.ShowError(L["Open the chat box, then Shift-click to share it in a fight."])
    end
end

-- The part of the strip whose tooltip is showing, and what it last said, so
-- the countdown driver can redraw it the moment a second ticks over.
local tipFrame, tipSaid, refreshing

local function tipShown(self, said)
    tipFrame, tipSaid = self, said
end

function hover(self)
    local b = self.base
    if not (b and GameTooltip) then return end
    local line, value
    if b.taker then
        line, value = string.format(L["%s takes it in"], sideName(b.taker)), clock(left(b) or 0)
    elseif b.owner then
        line, value = L["Held by"], sideName(b.owner)
    end
    local said = b.name .. "" .. (line or "") .. "" .. (value or "")
    if refreshing and tipSaid == said then return end
    local Tips = DUI.Tips
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    Tips.Title(b.name)
    if line then
        Tips.Line(line, value)
    else
        Tips.Text(L["Nobody holds it."])
    end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
    tipShown(self, said)
end

function unhover()
    tipFrame, tipSaid = nil, nil
    if GameTooltip then GameTooltip:Hide() end
end

-- Redraws the hovered tooltip when its words change; a part that went away
-- takes its tooltip with it.
local function refreshTip()
    local f = tipFrame
    if not f then return end
    if not f:IsVisible() then unhover() return end
    local draw = f:GetScript("OnEnter")
    if not draw then return end
    refreshing = true
    DUI.SafeCall(draw, f)
    refreshing = false
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

local function takesMouse(f)
    f:EnableMouse(true)
    f:SetScript("OnMouseUp", clicked)
    f:SetScript("OnEnter", function(self)
        overChip = self
        hover(self)
        sayOver(self)
    end)
    f:SetScript("OnLeave", function(self)
        -- The secure button laid on top takes the pointer: the tooltip stays.
        if sayButton and sayButton.chip == self and sayButton:IsShown() then return end
        if overChip == self then overChip = nil end
        unhover()
    end)
end

-- Where the halves', chips' and start bar's border, shadow and background
-- come from (Style.LookOf): General's, or their own on the QoL page.
local LOOK = { "QoL", "bgFrame" }

local function newChip()
    local c = CreateFrame("Frame", nil, holder)
    c.shell = Style.Shell(c, { look = LOOK })
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetTexture(Bg.ICON_ART)
    local ink = Style.INK.TEXT
    c.icon:SetVertexColor(ink[1], ink[2], ink[3])
    -- The holder's color rises faintly from the chip's floor.
    c.floor = c:CreateTexture(nil, "BACKGROUND", nil, 2)
    c.floor:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 1, 1)
    c.floor:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.floor:SetColorTexture(1, 1, 1, 1)
    c.floor:Hide()
    c.icon:SetPoint("CENTER", c, "CENTER", 0, 0)
    c.drain = DUI.Widgets.Bar(c, Bg.DRAIN)
    c.drain:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    c.drain:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
    c.drain:SetMinMaxValues(0, 1)
    c.drain:Hide()
    -- The icon says what the base is (tower, graveyard, mine...); the short
    -- name goes under the chip so it never covers it.
    c.short = Style.Text(c, Style.SIZE.tiny, "CENTER")
    c.short:SetPoint("TOP", c, "BOTTOM", 0, -Bg.NAME_GAP)
    Style.InkText(c.short, "LABEL")
    c.secs = Style.Text(c, Style.SIZE.tiny, "RIGHT")
    c.secs:SetPoint("RIGHT", c, "RIGHT", -Bg.SECS_PAD, Bg.DRAIN / 2)
    Style.InkText(c.secs, "pop")
    c.secs:Hide()
    takesMouse(c)
    holder.chips[#holder.chips + 1] = c
    return c
end

local function paintChip(c, b, w, size)
    c:SetSize(w, size)
    c.icon:SetSize(size * Bg.ICON, size * Bg.ICON)
    -- With the seconds on, the icon moves left to make room for them.
    local secs = db("bgChipSeconds") == true and b.taker ~= nil
    c.icon:ClearAllPoints()
    if secs then
        c.icon:SetPoint("LEFT", c, "LEFT", Bg.SECS_PAD, Bg.DRAIN / 2)
    else
        c.icon:SetPoint("CENTER", c, "CENTER", 0, Bg.DRAIN / 2)
    end
    c.secs:SetShown(secs)
    local ts = chipTextSize()
    if c.ts ~= ts then
        c.ts = ts
        Style.SetTextSize(c.short, ts)
        Style.SetTextSize(c.secs, ts)
    end
    local st = b.tex and Bg.STATE[b.tex]
    local kind = st and st.kind or b.kind
    local cell = kind and Bg.ICON_CELL[kind]
    c.kind = kind
    if cell then
        c.icon:SetTexCoord(cell / Bg.ICON_CELLS, (cell + 1) / Bg.ICON_CELLS, 0, 1)
        c.icon:Show()
    else
        c.icon:Hide()
    end
    local key = b.owner and KEY[b.owner] or nil
    c.floor:SetHeight(size * Bg.FLOOR)
    c.floor:SetShown(key ~= nil)
    if key and (c.floor.key ~= key or c.floor.painted ~= DUI.DB.General()) then
        c.floor.key, c.floor.painted = key, DUI.DB.General()
        local _, hi = DUI.Gradients.RGB(key)
        c.floor:SetGradient("VERTICAL", CreateColor(hi[1], hi[2], hi[3], Bg.FLOOR_ALPHA), CreateColor(hi[1], hi[2], hi[3], 0))
    end
    local takerKey = b.taker and KEY[b.taker] or nil
    c.drain:SetShown(takerKey ~= nil)
    if takerKey and c.drain.key ~= takerKey then
        c.drain.key = takerKey
        DUI.Widgets.BarPair(c.drain, DUI.Gradients.Colors(takerKey))
    end
    c.short:SetText(Bg.Short(b.name))
end

-- Places a chip for each base being taken: the Alliance's captures left of
-- the middle, the Horde's right of it, each side growing outward with the
-- base closest to falling nearest the middle. Returns the height used.
local function layoutStrip(list, top)
    local size, cw = sized("bgChipHeight", Bg.CHIP), sized("bgChipWidth", Bg.CHIP_W)
    local bySide = { [ALLY] = {}, [HORDE] = {} }
    local shown = on("bgChips")
    for _, b in ipairs(list) do
        b.chip = nil
        if shown and b.taker then table.insert(bySide[b.taker], b) end
    end
    local now = GetTime()
    local function soonest(a, b)
        local la, lb = left(a, now) or 0, left(b, now) or 0
        if la ~= lb then return la < lb end
        return a.id < b.id
    end
    local used = 0
    for _, side in ipairs({ ALLY, HORDE }) do
        table.sort(bySide[side], soonest)
        for i, b in ipairs(bySide[side]) do
            used = used + 1
            local c = holder.chips[used] or newChip()
            c.base, b.chip = b, c
            paintChip(c, b, cw, size)
            c:ClearAllPoints()
            local x = Bg.GAP / 2 + (i - 1) * (cw + Bg.GAP)
            if side == ALLY then
                c:SetPoint("TOPRIGHT", holder, "TOP", -x, -top)
            else
                c:SetPoint("TOPLEFT", holder, "TOP", x, -top)
            end
            c:Show()
        end
    end
    for i = used + 1, #holder.chips do
        holder.chips[i]:Hide()
        holder.chips[i].base = nil
    end
    return used > 0 and top + size + Bg.NAME_GAP + chipTextSize() + Bg.GAP or top
end

-- What a breakdown row's state says, and its color.
local STATE_TEXT = {
    standing = { L["Standing@@tower"], "VALUE" },
    held = { L["Held"], "VALUE" },
    attack = { L["Under attack %s"], "WARN" },
    taking = { L["Taking it %s"], "GOOD" },
    destroyed = { L["Destroyed"], "OFF" },
}
local TITLE = { towers = L["Towers"], gy = L["Graveyards"], bases = L["Bases"] }

local function showBreakdown(self)
    if not GameTooltip then return end
    local Tips = DUI.Tips
    local _, hi = DUI.Gradients.RGB(KEY[self.side])
    local rows, said = Bg.Breakdown(self.side, self.what), { self.side, self.what }
    for _, r in ipairs(rows) do
        local t = STATE_TEXT[r.state]
        r.text = r.secs and string.format(t[1], clock(r.secs)) or t[1]
        said[#said + 1] = r.name .. "" .. r.text
    end
    said = table.concat(said, "")
    if refreshing and tipSaid == said then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    Tips.Title(sideName(self.side), hi[1], hi[2], hi[3])
    Tips.Sub(TITLE[self.what])
    for _, r in ipairs(rows) do
        Tips.Line(r.name, r.text, Style.INK[STATE_TEXT[r.state][2]])
    end
    if #rows == 0 then Tips.Text(L["None."]) end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
    tipShown(self, said)
end

-- The side summary: Alliance on the left, Horde on the right, meeting on a
-- slant, each in its side's colors growing lighter toward the middle. Each
-- half's text comes in two parts (towers and graveyards), each with its own
-- hover listing which ones they are.
local function newHalf(side)
    local h = CreateFrame("Frame", nil, holder)
    h:SetSize((Bg.SIDE_W + Bg.SIDE_OVERLAP) / 2, Bg.SIDE_H)
    h.shell = Style.Shell(h, { look = LOOK })
    -- Both cuts lean the same way so the halves sit side by side on one even
    -- seam; mirrored ends would open a V between them.
    if side == ALLY then
        Style.Slant(h, "right", Bg.SIDE_CUT)
    else
        Style.Slant(h, "left", Bg.SIDE_CUT, nil, "left")
    end
    h.fill = h:CreateTexture(nil, "BACKGROUND", nil, 2)
    h.fill:SetAllPoints(h)
    h.fill:SetColorTexture(1, 1, 1, 1)
    Style.Clip(h, h.fill, "inner")
    h.parts = {}
    for i = 1, 2 do
        local text = Style.Text(h, Style.SIZE.small, "LEFT")
        text:SetWordWrap(false)
        Style.InkText(text, "TEXT")
        local hit = CreateFrame("Frame", nil, h)
        hit:SetPoint("TOPLEFT", text, "TOPLEFT", -Bg.HIT_PAD, Bg.HIT_PAD)
        hit:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", Bg.HIT_PAD, -Bg.HIT_PAD)
        hit:EnableMouse(true)
        hit:SetScript("OnEnter", showBreakdown)
        hit:SetScript("OnLeave", unhover)
        hit.side = side
        h.parts[i] = { text = text, hit = hit }
    end
    h:Hide()
    return h
end

local function paintHalf(h, side)
    local key = KEY[side]
    if h.key == key and h.painted == DUI.DB.General() then return end
    h.key, h.painted = key, DUI.DB.General()
    local lo, hi = DUI.Gradients.Colors(key)
    if side == ALLY then
        h.fill:SetGradient("HORIZONTAL", lo, hi)
    else
        h.fill:SetGradient("HORIZONTAL", hi, lo)
    end
end

-- A count in white, its word in the label color.
local function part(fmt, n)
    local Hex = DUI.Win.Parts.Hex
    return Hex(Style.INK.LABEL) .. string.format(fmt, Hex(Style.INK.VALUE) .. n .. "|r" .. Hex(Style.INK.LABEL)) .. "|r"
end

-- A half's parts from left to right: { what, text }. The Alliance's towers
-- sit at its outer (left) end, the Horde's at theirs (right).
local function halfParts(side, has)
    if has.bases then
        return { { "bases", part(has.bases == 1 and L["%s base"] or L["%s bases"], has.bases) } }
    end
    local towers = { "towers", part(L["%s towers"], has.towers .. "/" .. Bg.TOWERS) }
    local gy = { "gy", part(L["%s GY"], has.gy) }
    if side == ALLY then return { towers, gy } end
    return { gy, towers }
end

-- Sets a half's parts and centers them as one line inside it.
local function fillHalf(h, side, has, ts)
    local list = halfParts(side, has)
    local widths, total = {}, 0
    for i, p in ipairs(h.parts) do
        local want = list[i]
        if want then
            p.what, p.hit.what = want[1], want[1]
            if h.ts ~= ts then Style.SetTextSize(p.text, ts) end
            if p.shownText ~= want[2] then
                p.shownText = want[2]
                p.text:SetText(want[2])
            end
            p.text:Show()
            p.hit:Show()
            widths[i] = plainNumber(p.text:GetStringWidth()) or 0
            total = total + widths[i] + (i > 1 and ts * Bg.PART_GAP or 0)
        else
            p.what, p.hit.what = nil, nil
            p.text:Hide()
            p.hit:Hide()
        end
    end
    h.ts = ts
    local x = (side == ALLY and -Bg.SIDE_CUT / 2 or Bg.SIDE_CUT / 2) - total / 2
    for i, p in ipairs(h.parts) do
        if list[i] then
            p.text:ClearAllPoints()
            p.text:SetPoint("LEFT", h, "CENTER", x, 0)
            x = x + widths[i] + ts * Bg.PART_GAP
        end
    end
end

-- Lays out both halves. Returns the height used.
local function layoutSides(top)
    local sides = on("bgSides") and Bg.Sides() or nil
    local W, H, ts = sized("bgSideWidth", Bg.SIDE_W), sized("bgSideHeight", Bg.SIDE_H), textSize()
    for _, side in ipairs({ ALLY, HORDE }) do
        local h = holder.sides[side]
        if sides then
            paintHalf(h, side)
            if h.w ~= W or h.h ~= H then
                h.w, h.h = W, H
                h:SetSize((W + Bg.SIDE_OVERLAP) / 2, H)
                if side == ALLY then
                    Style.Slant(h, "right", Bg.SIDE_CUT)
                else
                    Style.Slant(h, "left", Bg.SIDE_CUT, nil, "left")
                end
            end
            fillHalf(h, side, sides[side], ts)
            h:ClearAllPoints()
            if side == ALLY then
                h:SetPoint("TOPLEFT", holder, "TOP", -W / 2, -top)
            else
                h:SetPoint("TOPRIGHT", holder, "TOP", W / 2, -top)
            end
            if not h:IsShown() then
                h:SetAlpha(1)
                h:Show()
                Motion.SlideIn(h, side == ALLY and -12 or 12, 0, Motion.FAST)
            end
        else
            h:Hide()
        end
    end
    return sides and top + H + Bg.GAP or top
end

-- Text and fills for the seconds left; the driver runs it while anything counts.
local function tick()
    local now = GetTime()
    local counting = false
    for _, c in ipairs(holder.chips) do
        local b = c.base
        if b and b.taker and c:IsShown() then
            local l = left(b, now) or 0
            if l > 0 and not sample then counting = true end
            -- Fills up as the capture runs, full when the base falls.
            c.drain:SetValue(b.total and b.total > 0 and 1 - l / b.total or 1)
            if c.secs:IsShown() then
                local text = clock(l)
                if c.secs.shownText ~= text then
                    c.secs.shownText = text
                    c.secs:SetText(text)
                end
            end
        end
    end
    local side, secs
    if on("bgWin") then side, secs = Bg.Win(now) end
    holder.win:SetShown(side ~= nil)
    if side then
        if secs > 0 and not sample then counting = true end
        local _, hi = DUI.Gradients.RGB(KEY[side])
        -- This runs every frame, and the words change once a second.
        local line, s = holder.win, whole(secs)
        if line.side ~= side or line.secs ~= s or line.r ~= hi[1] or line.g ~= hi[2] or line.b ~= hi[3] then
            line.side, line.secs, line.r, line.g, line.b = side, s, hi[1], hi[2], hi[3]
            line:SetText(string.format(L["%s wins in %s"], sideName(side), DUI.Win.Parts.Hex(hi) .. clock(secs) .. "|r"))
        end
    end
    refreshTip()
    return counting
end

-- The map's change event doesn't always come when a base falls or is
-- defended (seen in game: Alterac Valley bases sat at 0:00 after falling),
-- so while any base is being taken the map is read again every few moments.
local recheck
local function taking()
    if sample or not here then return false end
    for _, b in pairs(bases) do
        if b.taker then return true end
    end
    return false
end

local function watchMap()
    if taking() and enabled() then
        if not recheck then
            recheck = C_Timer.NewTicker(Bg.RECHECK, function()
                if not here then return end
                read()
                Bg.Update()
            end)
        end
    elseif recheck then
        recheck:Cancel()
        recheck = nil
    end
end

local function drive()
    watchMap()
    if tick() then
        if not holder:GetScript("OnUpdate") then
            holder:SetScript("OnUpdate", function() if not tick() then holder:SetScript("OnUpdate", nil) end end)
        end
    else
        holder:SetScript("OnUpdate", nil)
    end
end

local function build()
    if holder then return end
    holder = CreateFrame("Frame", "DaylightUIBgTimers", UIParent)
    holder:SetSize(Bg.WIDTH, Bg.CHIP)
    holder:Hide()
    holder.chips = {}
    holder.sides = { [ALLY] = newHalf(ALLY), [HORDE] = newHalf(HORDE) }
    holder.win = Style.Text(holder, Style.SIZE.small, "CENTER")
    holder.win:SetPoint("TOP", holder, "TOP", 0, 0)
    Style.InkText(holder.win, "LABEL")
    holder.win:Hide()
    -- The handle's size times the Size setting.
    DUI.Movers.Register(holder, Bg.MOVER, "Battleground timers", { "TOP", nil, "TOP", 0, -120 },
        { active = enabled, scale = function(sc) holder:SetScale(sc * sized("bgScale", 1)) end })
end

local function sampleWanted()
    if DUI.testMode and DUI.TestPartShown(Bg.TEST_PART) then return true end
    return DUI.Movers and DUI.Movers.unlocked == true
end

-- An Arathi Basin in play, for test mode and unlocking.
local function makeSample()
    local now = GetTime()
    local function base(id, name, x, owner, tex, taker, secs)
        return { id = id, name = name, x = x, row = 1, owner = owner, tex = tex, taker = taker,
                 total = taker and 61 or nil, endsAt = taker and now + secs or nil }
    end
    local s = {
        base(1, L["Stables"], 0.40, ALLY, 38),
        base(2, L["Lumber Mill"], 0.20, ALLY, 24, HORDE, 42),
        base(3, L["Blacksmith"], 0.45, HORDE, 30),
        base(4, L["Gold Mine"], 0.70, ALLY, 18),
        base(5, L["Farm"], 0.60, nil, 32, ALLY, 7),
    }
    local out = { bases = {}, win = ALLY, winLeft = 192 }
    for _, b in ipairs(s) do out.bases[b.id] = b end
    return out
end

-- Shows, fills or hides everything for what's going on now.
function Bg.Update()
    local wantSample = enabled() and sampleWanted() and not here and not start
    local show = enabled() and (here ~= nil or wantSample or start ~= nil)
    if not show then
        sample = nil
        watchMap()
        if holder then
            holder:SetScript("OnUpdate", nil)
            if holder:IsShown() then
                Motion.Tween(holder, holder:GetAlpha(), 0, Motion.NORMAL,
                    function(a) holder:SetAlpha(a) end, function() if not Bg.Showing() then holder:Hide() end end)
            end
        end
        return
    end
    build()
    if wantSample then
        sample = sample or makeSample()
    else
        sample = nil
    end
    local list = Bg.Bases()
    local side = on("bgWin") and Bg.Win() or nil
    local top = 0
    holder:SetScale(DUI.Movers.Scale(Bg.MOVER) * sized("bgScale", 1))
    local ts = textSize()
    if holder.win.ts ~= ts then
        holder.win.ts = ts
        Style.SetTextSize(holder.win, ts)
    end
    local bar = startBar()
    if barWanted() then
        bar:SetMinMaxValues(0, start.total)
        bar:ClearAllPoints()
        bar:SetPoint("TOP", holder, "TOP", 0, 0)
        if not bar:IsShown() then
            bar:SetAlpha(1)
            bar:Show()
            Motion.SlideIn(bar, 0, 8, Motion.FAST)
        end
        top = Bg.BAR_H + Bg.GAP
    elseif bar:IsShown() and not bar.leaving then
        bar.leaving = true
        Motion.Tween(bar, 1, 0, Motion.FAST, function(a) bar:SetAlpha(a) end, function()
            bar.leaving = nil
            if not barWanted() then bar:Hide() end
        end)
    end
    holder.win:ClearAllPoints()
    holder.win:SetPoint("TOP", holder, "TOP", 0, -top)
    if side then top = top + ts + Bg.WIN_GAP end
    local y = layoutSides(top)
    y = layoutStrip(list, y)
    holder:SetHeight(math.max(1, y))
    if not holder:IsShown() then
        holder:SetAlpha(0)
        holder:Show()
        Motion.Tween(holder, 0, 1, Motion.NORMAL, function(a) holder:SetAlpha(a) end)
    end
    drive()
end

function Bg.Showing()
    return enabled() and (here ~= nil or start ~= nil or (sampleWanted() and sample ~= nil))
end

-- ---------------------------------------------------------------------
-- The start countdown
-- ---------------------------------------------------------------------

local function startType()
    return Enum and Enum.StartTimerType and Enum.StartTimerType.PvPBeginTimer
end

-- The game's countdown frames running a battleground start (TimerTracker).
local function eachGameTimer(fn)
    local tt, kind = _G.TimerTracker, startType()
    if type(tt) ~= "table" or type(tt.timerList) ~= "table" or kind == nil then return end
    for _, t in pairs(tt.timerList) do
        if type(t) == "table" and t.type == kind and not t.isFree then fn(t) end
    end
end

-- The game sometimes makes or reuses its frame a moment after the event, so
-- this runs on every tick.
local function veil()
    eachGameTimer(function(t)
        if not veiled[t] then
            veiled[t] = true
            t:SetAlpha(0)
        end
    end)
end

-- At zero the game frees its countdown and plays its faction logo for over a
-- second; giving the frame back before that ends would show the logo halfway.
local unveilWaiting = false
local function unveil()
    for t in pairs(veiled) do
        local go = t.GoTextureAnim
        if not (go and go:IsPlaying()) then
            t:SetAlpha(1)
            veiled[t] = nil
        end
    end
    if next(veiled) and not unveilWaiting then
        unveilWaiting = true
        C_Timer.After(Motion.NORMAL, function()
            unveilWaiting = false
            if not start then unveil() end
        end)
    end
end

-- The big numbers' size, from the setting; kept when it hasn't changed.
local function sizeCount()
    local n = countSize()
    if count.size == n then return end
    count.size = n
    count:SetSize(n * 3, n * 1.6)
    count.host:SetSize(n * 3, n)
    Style.SetTextSize(count.num, n)
end

local function buildCount()
    if count then return end
    count = CreateFrame("Frame", "DaylightUIBgCount", UIParent)
    count:SetSize(Bg.COUNT_SIZE * 3, Bg.COUNT_SIZE * 1.6)
    count:SetFrameStrata("HIGH")
    count:Hide()
    count.host = CreateFrame("Frame", nil, count)
    count.host:SetSize(Bg.COUNT_SIZE * 3, Bg.COUNT_SIZE)
    count.host:SetPoint("CENTER", count, "CENTER", 0, 0)
    count.glow = count:CreateTexture(nil, "BACKGROUND")
    count.glow:SetTexture(Bg.GLOW_ART)
    count.glow:SetBlendMode("ADD")
    count.glow:SetPoint("CENTER", count, "CENTER", 0, 0)
    count.glow:Hide()
    count.ring = count:CreateTexture(nil, "ARTWORK")
    count.ring:SetTexture(Bg.RING_ART)
    count.ring:SetBlendMode("ADD")
    count.ring:SetPoint("CENTER", count, "CENTER", 0, 0)
    count.ring:Hide()
    count.num = Style.Text(count.host, Bg.COUNT_SIZE, "CENTER")
    count.num:SetPoint("CENTER", count.host, "CENTER", 0, 0)
    DUI.Movers.Register(count, Bg.COUNT_MOVER, "Battleground start", { "CENTER", nil, "CENTER", 0, 180 },
        { active = enabled })
end

function startBar()
    if holder.start then return holder.start end
    local bar = Style.Bar(holder)
    bar:SetSize(Bg.WIDTH, Bg.BAR_H)
    bar.shell = Style.Shell(bar, { look = LOOK })
    Style.Slant(bar, "right", Bg.CUT)
    Style.AngleFill(bar, "right", Bg.CUT)
    Style.PaintAccentBar(bar)
    bar.name = Style.Text(bar, Style.SIZE.small, "LEFT")
    bar.name:SetPoint("LEFT", bar, "LEFT", 7, 0)
    Style.InkText(bar.name, "TEXT")
    bar.name:SetText(L["Battle begins"])
    bar.time = Style.Text(bar, Style.SIZE.small, "RIGHT")
    bar.time:SetPoint("RIGHT", bar, "RIGHT", -(Bg.CUT + 5), 0)
    Style.InkText(bar.time, "VALUE")
    bar:Hide()
    holder.start = bar
    return bar
end

-- The bar is up while the countdown is above the big numbers.
function barWanted()
    return start ~= nil and start.endAt - GetTime() >= Bg.START_BIG
end

-- Motion.Tween hands its step an eased value; this is the plain time back.
local function plainTime(e)
    return 1 - (1 - math.min(1, math.max(0, e))) ^ (1 / 3)
end

-- The last number swells while a ring of light in the accent races out from
-- it and a glow flares behind, then all of it fades: two slow steps, so the
-- moment reads before it goes.
local function burst()
    local host, ring, glow = count.host, count.ring, count.glow
    local function done()
        count:Hide()
        host:SetScale(1)
        host:SetAlpha(1)
        ring:Hide()
        glow:Hide()
        unveil()
    end
    if not Motion.On() then return done() end
    -- Without the burst the last number only fades.
    if not on("bgBurst") then
        Motion.Tween("qol:bgburst", 0, 1, Motion.NORMAL, function(e)
            host:SetAlpha(1 - plainTime(e))
        end, done)
        return
    end
    local n = count.size or Bg.COUNT_SIZE
    local swell = 1 + (Bg.BURST - 1) * Bg.BURST_SWELL
    local ringMid = Bg.RING_FROM + (Bg.RING_TO - Bg.RING_FROM) * Bg.BURST_SWELL
    Style.PaintAccent(ring, 1)
    Style.PaintAccent(glow, 1)
    glow:SetSize(n * 3, n * 3)
    ring:Show()
    glow:Show()
    local function fade(e)
        local p = plainTime(e)
        host:SetScale(swell + (Bg.BURST - swell) * e)
        host:SetAlpha(1 - p)
        local size = n * (ringMid + (Bg.RING_TO - ringMid) * e)
        ring:SetSize(size, size)
        ring:SetAlpha(1 - p)
        glow:SetAlpha(0.8 * (1 - p))
    end
    Motion.Tween("qol:bgburst", 0, 1, Motion.SLOW, function(e)
        host:SetScale(1 + (swell - 1) * e)
        host:SetAlpha(1)
        local size = n * (Bg.RING_FROM + (ringMid - Bg.RING_FROM) * e)
        ring:SetSize(size, size)
        ring:SetAlpha(1)
        glow:SetAlpha(0.8 * e)
    end, function()
        Motion.Tween("qol:bgburst", 0, 1, Motion.SLOW, fade, done)
    end)
end

-- The countdown ticks on a frame of its own: the big numbers' frame stays
-- hidden while the bar counts, and the game runs no OnUpdate on a hidden frame.
local clockFrame

local function stopCount()
    if clockFrame then
        clockFrame:SetScript("OnUpdate", nil)
        clockFrame:Hide()
    end
end

local function countTick()
    if not start then return stopCount() end
    veil()
    local l = start.endAt - GetTime()
    if l <= 0 then
        start = nil
        stopCount()
        Bg.Update()
        return burst()
    end
    local bar = holder and holder.start
    if l >= Bg.START_BIG then
        if bar and bar:IsShown() then
            bar:SetValue(l)
            local text = clock(l)
            if bar.shownText ~= text then
                bar.shownText = text
                bar.time:SetText(text)
            end
        end
        return
    end
    if bar and bar:IsShown() then Bg.Update() end
    buildCount()
    if not count:IsShown() then
        count:SetAlpha(1)
        count:Show()
    end
    local n = math.ceil(l)
    if count.shownN ~= n then
        count.shownN = n
        count.num:SetText(n)
        Style.InkText(count.num, n <= Bg.ACCENT_FROM and "pop" or "VALUE")
    end
    local into = n - l
    local scale, alpha = Motion.Beat(into)
    -- The last number stays to burst instead of shrinking away.
    if n == 1 and into >= Motion.BEAT.inDur then scale, alpha = 1, 1 end
    count.host:SetScale(scale)
    count.host:SetAlpha(alpha)
end

-- START_TIMER (timerType, seconds left, total).
function Bg.OnStartTimer(kind, seconds, total)
    if kind ~= startType() then return end
    seconds, total = plainNumber(seconds), plainNumber(total)
    if not enabled() or not on("bgStart") or not seconds or seconds <= 0 then
        start = nil
        stopCount()
        unveil()
        if count then count:Hide() end
        Bg.Update()
        return
    end
    start = { endAt = GetTime() + seconds, total = (total and total > 0) and total or seconds }
    buildCount()
    sizeCount()
    count.shownN = nil
    if holder then startBar():SetMinMaxValues(0, start.total) end
    Bg.Update()
    countTick()
    if not start then return end
    clockFrame = clockFrame or CreateFrame("Frame", "DaylightUIBgClock", UIParent)
    clockFrame:SetScript("OnUpdate", countTick)
    clockFrame:Show()
end

-- A 15 second countdown now, for the options page and /dui bgstart.
function Bg.PreviewStart()
    Bg.OnStartTimer(startType(), 15, 120)
end

function Bg.StopStart()
    start = nil
    stopCount()
    unveil()
    if count then count:Hide() end
    Bg.Update()
end

-- ---------------------------------------------------------------------
-- Where you are, and the one question for players from before
-- ---------------------------------------------------------------------

local function ask()
    if db("bgTimersAsk") ~= true or enabled() or not here then return end
    DUI:Set("QoL", "bgTimersAsk", nil)
    DUI.Widgets.Ask({
        key = "bgtimers",
        text = L["Daylight UI can now show battleground timers: a start countdown in its own look, and in Alterac Valley and Arathi Basin what each side holds and how long until each base being taken falls. Turn them on?"],
        yes = L["Turn on"],
        onYes = function() DUI:Set("QoL", "bgTimers", true) end,
    })
end

local function arrive(event)
    -- The game frees its start countdown on a loading screen and nowhere else.
    -- A zone change can come after START_TIMER while the game's bar keeps
    -- running, so dropping the countdown then would show the game's bar again.
    if start and event == "PLAYER_ENTERING_WORLD" then
        start = nil
        stopCount()
        unveil()
        if count then count:Hide() end
    end
    local id = select(8, GetInstanceInfo())
    local m = plainNumber(id) and Bg.MAPS[id] or nil
    if m then m.instance = id end
    if not m then forget() end
    if m ~= here then
        here = m
        wipe(bases)
        wipe(said)
        score = nil
    end
    if here then
        read()
        readScore()
        if db("bgTimersAsk") == true and not enabled() then
            C_Timer.After(Bg.ASK_DELAY, function() DUI.AfterCombat(ask, "qol:bgask") end)
        end
    end
    Bg.Update()
end

function Bg.Enable(m)
    mod = m
    if not Bg.wired then
        Bg.wired = true
        DUI.RegisterEvent("PLAYER_ENTERING_WORLD", arrive)
        DUI.RegisterEvent("ZONE_CHANGED_NEW_AREA", arrive)
        DUI.RegisterEvent("AREA_POIS_UPDATED", function()
            if not here then return end
            read()
            if enabled() then Bg.Update() end
        end)
        DUI.RegisterEvent("UPDATE_UI_WIDGET", function(_, info)
            if not (here and here.kind == "ab") then return end
            local id = type(info) == "table" and plainNumber(info.widgetID)
            if id ~= Bg.SCORE_WIDGET then return end
            readScore()
            if enabled() then Bg.Update() end
        end)
        DUI.RegisterEvent("START_TIMER", function(_, kind, seconds, total) Bg.OnStartTimer(kind, seconds, total) end)
        DUI.RegisterEvent("STOP_TIMER_OF_TYPE", function(_, kind)
            if kind == startType() and start then Bg.StopStart() end
        end)
        DUI.RegisterTestPart(Bg.TEST_PART, "Battleground timers", 96, enabled)
        DUI.RegisterCommand("bg", function()
            DUI.SetTestMode(not DUI.testMode)
        end, L["/dui bg - show or hide the battleground timers sample (test mode)"])
        DUI.RegisterCommand("bgstart", Bg.PreviewStart, L["/dui bgstart - preview the battleground start countdown"])
        DUI.On("TestModeChanged", Bg.Update)
        DUI.On("TestPartChanged", function(key) if key == Bg.TEST_PART then Bg.Update() end end)
        DUI.On("UnlockChanged", Bg.Update)
        DUI.On("StyleChanged", function() if holder and holder:IsShown() then Bg.Update() end end)
    end
    arrive()
end

function Bg.Refresh(m)
    mod = m
    if start and not (enabled() and on("bgStart")) then Bg.StopStart() return end
    if holder then DUI.Movers.Apply(Bg.MOVER) end
    Bg.Update()
end
