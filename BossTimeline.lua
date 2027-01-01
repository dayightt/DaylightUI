-- The boss timeline in Daylight UI's look: an angled track the boss's next
-- abilities slide along, to its bright end. The game says what comes and when
-- (C_EncounterTimeline), addons like DBM can add their own, and the game's own
-- timeline is put away while this one runs.
--
-- In a boss fight an ability's name, icon, color and spell are secret: they go
-- straight to the setters that take them. The time left stays plain, so place
-- and size are ordinary sums.

local _, DUI = ...
local Style, Motion, Pixel = DUI.Style, DUI.Motion, DUI.Pixel
local L = DUI.L

local BT = {}
DUI.BossTimeline = BT

DUI.DB.GENERAL_DEFAULTS.bossTimeline = {
    enabled = DUI.ForGame(false, true),
    dir = "vertical",       -- vertical | horizontal
    land = "start",         -- where abilities land: start (left, or bottom) | end (right, or top)
    nameSide = "left",      -- upright: which side the names are on
    length = 600, thick = 26, icon = 26,
    names = true, seconds = true, marks = true,
    lane = 1, alpha = 1,
    show = "boss",          -- boss | always
    tip = "cursor",         -- cursor | default | off
}

BT.KEY = "boss.timeline"
-- Standing, it starts where the game's own timeline does (its Edit Mode preset:
-- the bottom right corner of a 55 wide frame at -457, 336, the line in its
-- middle). Lying there it would cover the player frame, so flat it's up top,
-- under the warnings.
BT.HOME = { vertical = { "BOTTOM", nil, "BOTTOM", -484, 336 }, horizontal = { "TOP", nil, "TOP", 0, -200 } }
BT.SPAN = 45                    -- seconds on the track; anything later waits at its far end
BT.TICKS = { 5, 10, 20, 30 }
BT.CUT = 12 / 26                -- the angled end's width for the track's thickness
BT.HOT_SIZE = 38 / 26           -- how much an ability about to land grows
BT.FAR_ALPHA, BT.HELD_ALPHA = 0.6, 0.55
BT.RED, BT.END = { 0.89, 0.325, 0.302 }, { 1, 0.851, 0.831 }
BT.TINT = 0.35                  -- the red over the last seconds
BT.NAME_ROOM = 130              -- names closer than this step up a row
BT.NAME_TALL = 14
BT.SLIDE = 25                   -- how far a canceled ability slides off
BT.EASE = 12                    -- how fast sizes and moved icons settle, per second

local WHITE = "Interface\\Buttons\\WHITE8x8"

local function api(name)
    local fn = type(C_EncounterTimeline) == "table" and C_EncounterTimeline[name]
    return type(fn) == "function" and fn or nil
end
-- The game's answer, or nil when the ability is already gone.
local function ask(name, ...)
    local fn = api(name)
    if not fn then return nil end
    local ok, a, b = DUI.SafeReturn(fn, ...)
    if ok then return a, b end
end
local function db() return DUI:Get("general", "bossTimeline") end

function BT.Available() return ask("IsFeatureAvailable") == true end
function BT.On() return BT.Available() and db().enabled == true end

local STATE = Enum.EncounterTimelineEventState or { Active = 0, Paused = 1, Finished = 2, Canceled = 3 }
local TRACK = Enum.EncounterTimelineTrack or { Indeterminate = 4 }

-- ---------------------------------------------------------------------
-- A track and its abilities. The one on screen and the options preview are
-- both views; a view's entries bring their own time left.
-- ---------------------------------------------------------------------

local View = {}
View.__index = View

function View:Cfg() return self.cfg or db() end
function View:Upright() return self:Cfg().dir == "vertical" end

-- The point x along the track (from where abilities land) and y across it.
function View:At(x, y)
    local far = self:Cfg().land == "end"
    if self:Upright() then
        if far then return "TOP", y or 0, -x end
        return "BOTTOM", y or 0, x
    end
    if far then return "RIGHT", -x, y or 0 end
    return "LEFT", x, y or 0
end

function BT.Along(length, left)
    return length * math.sqrt(math.min(math.max(left, 0), BT.SPAN) / BT.SPAN)
end

-- cfg: its own settings table, else the player's.
function BT.New(parent, name, cfg)
    local v = setmetatable({ entries = {}, free = {}, order = {}, rows = {}, cfg = cfg }, View)
    local f = CreateFrame("Frame", name, parent)
    v.frame = f
    v.lane = CreateFrame("Frame", nil, f)
    v.lane:SetAllPoints(f)
    v.shellOpts = { bgAlpha = 1 }
    Style.Shell(v.lane, v.shellOpts)
    v.tint = v.lane:CreateTexture(nil, "ARTWORK")
    v.tint:SetTexture(WHITE)
    Style.Clip(v.lane, v.tint, "inner")
    v.ticks = {}
    for i, t in ipairs(BT.TICKS) do
        local k = { t = t, line = v.lane:CreateTexture(nil, "ARTWORK", nil, 1) }
        k.line:SetColorTexture(1, 1, 1, 0.16)
        k.text = Style.Text(v.lane, Style.SIZE.tiny, "CENTER")
        Style.InkText(k.text, "LABEL")
        k.text:SetText(t)
        v.ticks[i] = k
    end
    v.endGlow = v.lane:CreateTexture(nil, "OVERLAY", nil, 1)
    v.endGlow:SetTexture(Style.AURA_HALO)
    v.endGlow:SetBlendMode("ADD")
    DUI.Palette.Paint(v.endGlow, "SetVertexColor", BT.RED, 0.8)
    v.endLine = v.lane:CreateTexture(nil, "OVERLAY", nil, 2)
    v.endLine:SetColorTexture(BT.END[1], BT.END[2], BT.END[3], 1)
    v.step = function(_, dt) v:Step(dt) end
    v:Layout()
    return v
end

function View:Layout()
    local c, f = self:Cfg(), self.frame
    local up, far = self:Upright(), c.land == "end"
    local len, thick = tonumber(c.length) or 600, tonumber(c.thick) or 26
    self.length, self.thick = len, thick
    if up then f:SetSize(thick, len) else f:SetSize(len, thick) end
    self.cut = up and 0 or Pixel.Snap(f, thick * BT.CUT)
    Style.LayoutShell(Style.GetShell(self.lane))
    if up then Style.Slant(self.lane, nil) else Style.Slant(self.lane, far and "left" or "right", self.cut) end
    self.lane:SetAlpha(tonumber(c.lane) or 1)

    -- Red where abilities land, gone by the middle.
    local r, a = BT.RED, CreateColor(BT.RED[1], BT.RED[2], BT.RED[3], BT.TINT)
    local b = CreateColor(r[1], r[2], r[3], 0)
    self.tint:ClearAllPoints()
    self.tint:SetPoint(self:At(0))
    -- Inside the border, so the track keeps its dark edges.
    local inside = math.max(2, thick - 2 * Pixel.Px(f, DUI.DB.General().borderPx))
    if up then self.tint:SetSize(inside, len / 2) else self.tint:SetSize(len / 2, inside) end
    self.tint:SetGradient(up and "VERTICAL" or "HORIZONTAL", far and b or a, far and a or b)

    for _, k in ipairs(self.ticks) do
        local x = BT.Along(len, k.t)
        local p, dx, dy = self:At(x)
        k.line:ClearAllPoints()
        k.line:SetPoint("CENTER", self.lane, p, dx, dy)
        k.text:ClearAllPoints()
        if up then
            k.line:SetSize(thick, Pixel.Px(f, 1))
            -- Opposite the names, so the two never meet.
            local right = c.nameSide ~= "right"
            k.text:SetPoint(right and "LEFT" or "RIGHT", self.lane, p, (right and 1 or -1) * (thick / 2 + 6), dy)
        else
            k.line:SetSize(Pixel.Px(f, 1), thick)
            k.text:SetPoint("TOP", self.lane, p, dx, -thick / 2 - 7)
        end
    end
    for _, t in ipairs({ self.endLine, self.endGlow }) do
        t:ClearAllPoints()
        t:SetPoint("CENTER", self.lane, (self:At(0)))
    end
    local over = thick + 14
    if up then self.endLine:SetSize(over, 3); self.endGlow:SetSize(over + 14, 18)
    else self.endLine:SetSize(3, over); self.endGlow:SetSize(18, over + 14) end
    for _, e in pairs(self.entries) do self:Dress(e) end
    self.fresh = true
    self:Step(0)
end

-- An ability's icon

local function onEnter(e)
    local how, info = db().tip, e.info
    if how == "off" or not info then return end
    if how == "cursor" then GameTooltip:SetOwner(e, "ANCHOR_CURSOR_RIGHT")
    else GameTooltip_SetDefaultAnchor(GameTooltip, e) end
    local spell = info.spellID
    if type(spell) == "nil" then
        -- A sample is no real spell.
        DUI.Tips.Clear()
        DUI.Tips.Title(info.spellName)
        DUI.Tips.Text(L["The spell's tooltip when you point at an icon."])
        DUI.Tips.Flush(GameTooltip)
        return GameTooltip:Show()
    end
    -- A boss's spell is secret in the fight; the tooltip takes it all the same.
    if pcall(GameTooltip.SetSpellByID, GameTooltip, spell) then GameTooltip:Show() else GameTooltip:Hide() end
end
local function onLeave(e) if GameTooltip:IsOwned(e) then GameTooltip:Hide() end end

local function newEntry(v)
    local e = CreateFrame("Frame", nil, v.frame)
    e:SetScript("OnEnter", onEnter)
    e:SetScript("OnLeave", onLeave)
    e:SetMouseClickEnabled(false)
    e.glow = e:CreateTexture(nil, "BACKGROUND", nil, -8)
    e.glow:SetTexture(Style.AURA_HALO)
    e.glow:SetBlendMode("ADD")
    DUI.Palette.Paint(e.glow, "SetVertexColor", BT.RED, 1)
    e.rim = e:CreateTexture(nil, "BACKGROUND")
    e.rim:SetColorTexture(0, 0, 0, 1)
    e.rim:SetAllPoints(e)
    e.edge = e:CreateTexture(nil, "BACKGROUND", nil, 1)
    e.edge:SetTexture(WHITE)
    e.icon = e:CreateTexture(nil, "ARTWORK")
    Style.CropIcon(e.icon)
    -- The texts and marks lie over every icon near them.
    e.over = CreateFrame("Frame", nil, e)
    e.over:SetAllPoints(e)
    e.secs = Style.Text(e.over, Style.SIZE.small, "CENTER")
    e.secs:SetPoint("CENTER", e, "CENTER", 0, 0)
    e.name = Style.Text(e.over, Style.SIZE.body, "LEFT")
    e.name:SetWordWrap(false)
    e.status = Style.Text(e.over, Style.SIZE.tiny, "LEFT")
    e.status:SetWordWrap(false)
    Style.InkText(e.status, "WARN")
    e.roles, e.others = {}, {}
    for i = 1, 2 do
        e.roles[i] = e.over:CreateTexture(nil, "OVERLAY")
        e.others[i] = e.over:CreateTexture(nil, "OVERLAY")
    end
    return e
end

-- Sizes, insets and the sides texts sit on: on taking an icon out and when a
-- setting changes.
function View:Dress(e)
    local c, up = self:Cfg(), self:Upright()
    local one = Pixel.Px(e, 1)
    e.edge:ClearAllPoints()
    e.edge:SetPoint("TOPLEFT", e, "TOPLEFT", one, -one)
    e.edge:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", -one, one)
    e.icon:ClearAllPoints()
    e.icon:SetPoint("TOPLEFT", e, "TOPLEFT", 2 * one, -2 * one)
    e.icon:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", -2 * one, 2 * one)
    local m = math.max(10, (tonumber(c.icon) or 26) * 0.46)
    for i = 1, 2 do
        for side, set in pairs({ LEFT = e.roles, RIGHT = e.others }) do
            local t = set[i]
            t:SetSize(m, m)
            t:ClearAllPoints()
            t:SetPoint("CENTER", e, "TOP" .. side, 0, -(i - 1) * m)
        end
    end
    local left = up and c.nameSide ~= "right"
    local justify = (left or (not up and c.land == "end")) and "RIGHT" or "LEFT"
    e.name:SetJustifyH(justify)
    e.status:SetJustifyH(justify)
    e.rowAt = nil
    -- What View:Step set last, set again now.
    e.sizeAt, e.xAt, e.alphaAt = nil, nil, nil
end

-- Where a text goes: beside the icon upright, else above it, row steps up.
function View:PlaceTexts(e, row, both)
    local up = self:Upright()
    local key = (up and 100 or 0) + row * 2 + (both and 1 or 0)
    if e.rowAt == key then return end
    e.rowAt = key
    e.name:ClearAllPoints()
    e.status:ClearAllPoints()
    if up then
        local left = self:Cfg().nameSide ~= "right"
        local a, b, x = left and "RIGHT" or "LEFT", left and "LEFT" or "RIGHT", left and -10 or 10
        e.name:SetPoint(a, e, b, x, both and 7 or 0)
        e.status:SetPoint(a, e, b, x, both and -7 or 0)
    else
        local far = self:Cfg().land == "end"
        local a, b = far and "BOTTOMRIGHT" or "BOTTOMLEFT", far and "TOPRIGHT" or "TOPLEFT"
        local y = 5 + row * BT.NAME_TALL
        e.name:SetPoint(a, e, b, 0, y)
        e.status:SetPoint(a, e, b, 0, y + (both and BT.NAME_TALL + 2 or 0))
    end
end

local function paintColor(e, color)
    e.alphaAt = nil -- a new color puts the edge's alpha back to full
    if type(color) == "table" and not DUI.IsSecret(color) and color.tone then e.edge:SetVertexColor(unpack(color.tone))
    elseif type(color) == "table" and not DUI.IsSecret(color) and color.GetRGB then e.edge:SetVertexColor(color:GetRGB())
    else e.edge:SetVertexColor(Style.Neutral()) end
end

-- info: the game's (name, icon, spell). left(): seconds until it lands.
function View:Add(id, info, left, state, blocked, color)
    local old = self.entries[id]
    if old then self:Free(old) end
    local e = table.remove(self.free) or newEntry(self)
    e.id, e.info, e.left, e.state, e.blocked = id, info, left, state or STATE.Active, blocked == true
    e.x, e.size, e.leaving, e.said, e.wantName, e.wantStatus = nil, nil, nil, nil, nil, nil
    self.entries[id] = e
    e.icon:SetTexture(info.iconFileID)
    e.name:SetText(info.spellName)
    paintColor(e, color)
    self:Dress(e)
    e.name:SetAlpha(0)
    e.status:SetAlpha(0)
    e.glow:SetAlpha(0)
    e:SetAlpha(1)
    e:EnableMouseMotion(true)
    self.sorted = nil
    Motion.HoldAlpha(e.over, 0)
    Motion.AlphaTo(e.over, 1, Motion.FAST)
    e:Show()
    self:Step(0)
    Motion.Fade(e, 0, 1, Motion.FAST)
    self:Run()
    return e
end

function View:Free(e)
    if self.entries[e.id] == e then self.entries[e.id] = nil end
    for _, r in ipairs({ e.name, e.status, e.over }) do Motion.HoldAlpha(r, 0) end
    Motion.Tween(e, 0, 0, 0)
    e.leaving = nil
    if GameTooltip:IsOwned(e) then GameTooltip:Hide() end
    e:Hide()
    e:ClearAllPoints()
    self.free[#self.free + 1] = e
    self.sorted = nil
end

-- It landed (a quick flash) or was called off (it slides aside).
function View:Drop(id, landed)
    local e = self.entries[id]
    if not e then return end
    self.entries[id] = nil
    self.sorted = nil
    e.leaving = true
    e:EnableMouseMotion(false)
    if GameTooltip:IsOwned(e) then GameTooltip:Hide() end
    local x, size = e.x or 0, e.size or 26
    if landed then e.glow:SetAlpha(1) end
    Motion.Tween(e, 0, 1, Motion.NORMAL, function(p)
        e:SetAlpha(1 - p)
        if landed then
            e:SetSize(size * (1 + 0.35 * p), size * (1 + 0.35 * p))
        else
            e:ClearAllPoints()
            e:SetPoint("CENTER", self.frame, self:At(x, -BT.SLIDE * p))
        end
    end, function()
        if e.leaving then self:Free(e) end
    end)
    self:Run()
end

function View:Clear()
    for _, e in pairs(self.entries) do self:Free(e) end
    self:Run()
end

function View:Run()
    self.frame:SetScript("OnUpdate", next(self.entries) and self.step or nil)
end

local function secondsText(e, left, hot)
    if DUI.IsSecret(left) then
        e.said = nil
        return e.secs:SetFormattedText("%.0f", left)
    end
    local say
    if left <= 0 then say = ""
    elseif hot then say = string.format("%.1f", left)
    elseif left >= 100 then say = string.format("%dm", math.floor(left / 60 + 0.5))
    else say = tostring(math.ceil(left)) end
    if say ~= e.said then e.said = say; e.secs:SetText(say) end
end

local function statusOf(e, queued)
    if e.state == STATE.Paused then return COMBAT_WARNINGS_EVENT_STATUS_PAUSED or L["Paused"] end
    if e.blocked then return COMBAT_WARNINGS_EVENT_STATUS_BLOCKED or L["Blocked"] end
    if queued then return COMBAT_WARNINGS_EVENT_STATUS_QUEUED or L["Queued"] end
end

local function showText(e, key, on)
    if e[key] == on then return end
    local first = e[key] == nil
    e[key] = on
    Motion.AlphaTo(key == "wantName" and e.name or e.status, on and 1 or 0, first and not on and 0 or Motion.FAST)
end

local function sooner(a, b)
    if a.now ~= b.now then return a.now < b.now end
    return a.id < b.id
end

-- One frame: every ability to its spot. The soonest lies on top.
function View:Step(dt)
    local c, list = self:Cfg(), self.order
    wipe(list)
    for _, e in pairs(self.entries) do
        local left = e.left()
        if type(left) == "nil" then left = 0 end
        e.raw = left
        -- A hidden time can't be placed: it waits at the far end and only counts.
        e.now = DUI.IsSecret(left) and BT.SPAN or left
        list[#list + 1] = e
    end
    table.sort(list, sooner)
    local base, up = tonumber(c.icon) or 26, self:Upright()
    local rate = Motion.On() and math.min(1, dt * BT.EASE) or 1
    local level = self.frame:GetFrameLevel() + 3
    local hotAt, n = self.hotAt or 5, #list
    local rows, lastY = self.rows, nil
    wipe(rows)
    for i, e in ipairs(list) do
        local held = e.state == STATE.Paused
        local queued = e.now <= 0
        local hot = not held and not queued and e.now <= hotAt
        local size = hot and base * BT.HOT_SIZE or base
        e.size = (e.size and not self.fresh) and e.size + (size - e.size) * rate or size
        if math.abs(e.size - size) < 0.2 then e.size = size end
        local x = math.min(BT.Along(self.length, e.now), self.length - self.cut - base / 2)
        if e.x and not self.fresh and math.abs(x - e.x) > 3 then x = e.x + (x - e.x) * rate end
        e.x = x
        -- Only what changed is set: waiting and paused abilities stand still, and
        -- sizes only move as one is about to land.
        if e.sizeAt ~= e.size then
            e.sizeAt = e.size
            e:SetSize(e.size, e.size)
            Style.PlaceAuraHalo(e.glow, e, e.size)
        end
        if e.xAt ~= x then
            e.xAt = x
            e:ClearAllPoints()
            e:SetPoint("CENTER", self.frame, self:At(x))
        end
        if e.levelAt ~= level + (n - i) * 2 then
            e.levelAt = level + (n - i) * 2
            e:SetFrameLevel(e.levelAt)
            e.over:SetFrameLevel(e.levelAt + 1)
        end
        local far = e.now > BT.SPAN or DUI.IsSecret(e.raw)
        local a = held and BT.HELD_ALPHA or far and BT.FAR_ALPHA or 1
        if e.alphaAt ~= a then
            e.alphaAt = a
            e.icon:SetAlpha(a)
            e.edge:SetAlpha(a)
            e.rim:SetAlpha(a)
        end
        if e.gray ~= held then e.gray = held; e.icon:SetDesaturated(held) end
        local want = hot and 1 or 0
        if e.hot ~= hot then
            e.hot = hot
            Motion.AlphaTo(e.glow, want, Motion.FAST)
            Style.SetTextSize(e.secs, hot and Style.SIZE.head or Style.SIZE.small)
        end
        if c.seconds ~= false and not held then secondsText(e, e.raw, hot)
        elseif e.said ~= "" then e.said = ""; e.secs:SetText("") end

        -- Texts. Upright, a name too close to a sooner one waits; along the track it steps up.
        local status, row = statusOf(e, queued), 0
        local named = c.names ~= false and (up or hot or queued)
        if up then
            if lastY and math.abs(x - lastY) < BT.NAME_TALL then named, status = false, nil end
            if named or status then lastY = x end
        elseif named or status then
            while rows[row] and math.abs(x - rows[row]) < BT.NAME_ROOM do row = row + 1 end
            rows[row] = x
            if status and named then rows[row + 1] = x end
        end
        if status and e.saidStatus ~= status then e.saidStatus = status; e.status:SetText(status) end
        self:PlaceTexts(e, row, named and status ~= nil)
        showText(e, "wantName", named)
        showText(e, "wantStatus", status ~= nil)
    end
    self.fresh = nil
end

-- ---------------------------------------------------------------------
-- The game's timeline
-- ---------------------------------------------------------------------

local live, sampling
local waiting = {}      -- abilities the game keeps off the track for now
local listener = CreateFrame("Frame")
local EVENTS = { "ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_REMOVED", "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED",
    "ENCOUNTER_TIMELINE_EVENT_BLOCK_STATE_CHANGED", "ENCOUNTER_TIMELINE_EVENT_TRACK_CHANGED", "ENCOUNTER_TIMELINE_EVENT_COLOR_CHANGED",
    "ENCOUNTER_TIMELINE_EVENT_HIGHLIGHT", "ENCOUNTER_TIMELINE_STATE_UPDATED", "ENCOUNTER_STATE_CHANGED", "PLAYER_ENTERING_WORLD" }

-- Which of the role and danger icons the player keeps (the game's own setting).
local function wantedMarks()
    local M = Constants and Constants.EncounterTimelineIconMasks
    if not M then return nil end
    if C_CVar.GetCVarBool("encounterTimelineIconographyEnabled") ~= true then return 0 end
    local want = M.EncounterTimelineAllIcons
    local sets = { M.EncounterTimelineTankAlertIcons, M.EncounterTimelineHealerAlertIcons, M.EncounterTimelineDamageAlertIcons,
        M.EncounterTimelineDeadlyIcons, M.EncounterTimelineDispelIcons, M.EncounterTimelineEnrageIcons }
    for i, mask in pairs(sets) do
        if type(mask) == "number" and C_CVar.GetCVarBitfield("encounterTimelineIconographyHiddenMask", i) then
            want = bit.band(want, bit.bnot(mask))
        end
    end
    return want, M.EncounterTimelineRoleIcons, M.EncounterTimelineOtherIcons
end

local function paintMarks(e)
    for i = 1, 2 do e.roles[i]:SetTexture(nil); e.others[i]:SetTexture(nil) end
    if db().marks == false then return end
    local want, role, other = wantedMarks()
    if not want then return end
    ask("SetEventIconTextures", e.id, bit.band(role, want), e.roles)
    ask("SetEventIconTextures", e.id, bit.band(other, want), e.others)
end

local function over(state) return state == STATE.Finished or state == STATE.Canceled end

local function add(id, info)
    local state = ask("GetEventState", id)
    if type(state) == "nil" or over(state) then return end
    if ask("GetEventTrack", id) == TRACK.Indeterminate then
        waiting[id] = info
        return
    end
    waiting[id] = nil
    local e = live:Add(id, info, function() return ask("GetEventTimeRemaining", id) end, state,
        ask("IsEventBlocked", id), ask("GetEventColor", id))
    paintMarks(e)
end

local function addAll()
    live.hotAt = ask("GetEventHighlightTime") or 5
    for _, id in ipairs(ask("GetEventList") or {}) do
        local info = ask("GetEventInfo", id)
        if info then add(id, info) end
    end
end

-- What the game has right now, from scratch.
local function resync(on)
    wipe(waiting)
    live:Clear()
    if on then addAll() end
end

local function inFight()
    local E = C_InstanceEncounter
    if not (E and E.IsEncounterInProgress and E.IsEncounterInProgress() == true) then return false end
    return not E.ShouldShowTimelineForEncounter or E.ShouldShowTimelineForEncounter() == true
end

-- The game's own switch for boss timelines still counts: someone who turned
-- timelines off there never gets one from here.
local function wanted()
    if sampling then return true end
    if not BT.On() or ask("IsFeatureEnabled") ~= true then return false end
    return db().show == "always" or next(live.entries) ~= nil or inFight()
end

local function paintShown()
    local on = wanted()
    Motion.AlphaTo(live.frame, on and (tonumber(db().alpha) or 1) or 0, on and Motion.FAST or Motion.SLOW, true)
end

local function onEvent(_, event, a)
    if sampling then return end
    if event == "ENCOUNTER_TIMELINE_EVENT_ADDED" then add(a.id, a)
    elseif event == "PLAYER_ENTERING_WORLD" then resync(true)
    elseif event == "ENCOUNTER_TIMELINE_EVENT_REMOVED" then
        waiting[a] = nil
        live:Drop(a)
    elseif event == "ENCOUNTER_TIMELINE_EVENT_TRACK_CHANGED" then
        if waiting[a] then add(a, waiting[a])
        elseif live.entries[a] and ask("GetEventTrack", a) == TRACK.Indeterminate then
            waiting[a] = live.entries[a].info
            live:Drop(a)
        end
    elseif event == "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED" then
        local state = ask("GetEventState", a)
        if over(state) then
            waiting[a] = nil
            live:Drop(a, state == STATE.Finished)
        elseif live.entries[a] and type(state) ~= "nil" then live.entries[a].state = state end
    elseif live.entries[a] then
        local e = live.entries[a]
        if event == "ENCOUNTER_TIMELINE_EVENT_BLOCK_STATE_CHANGED" then e.blocked = ask("IsEventBlocked", a) == true
        elseif event == "ENCOUNTER_TIMELINE_EVENT_COLOR_CHANGED" then paintColor(e, ask("GetEventColor", a))
        elseif event == "ENCOUNTER_TIMELINE_EVENT_HIGHLIGHT" then Motion.Bump(e.icon) end
    end
    paintShown()
end

-- The game's frames go under a hidden one, so they never draw or work. Its
-- "no view" setting is left alone: the game's code then looks for a view that
-- doesn't exist. Nothing is moved while Edit Mode holds the frames.
local shelter = CreateFrame("Frame")
shelter:Hide()
local homes, wants, checking = {}, {}, false
local function settle()
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then
        if not checking then
            checking = true
            C_Timer.After(0.5, function() checking = false; settle() end)
        end
        return
    end
    for frame, away in pairs(wants) do
        local isAway = frame:GetParent() == shelter
        if away and not isAway then
            homes[frame] = frame:GetParent()
            frame:SetParent(shelter)
        elseif isAway and not away then
            frame:SetParent(homes[frame] or UIParent)
        end
    end
end
function BT.PutAway(frame, away)
    if type(frame) ~= "table" then return end
    wants[frame] = away
    settle()
end

-- Turned on from the options: the game's own switch comes along, since
-- without it the game sends nothing to show.
function BT.WakeGame(...)
    local names = { ... }
    DUI.AfterCombat(function()
        for _, cvar in ipairs(names) do
            if C_CVar.GetCVar(cvar) ~= nil and C_CVar.GetCVarBool(cvar) ~= true then DUI.SafeCall(C_CVar.SetCVar, cvar, "1") end
        end
    end, "bosswake" .. names[1])
end

-- Samples: test mode, unlock and the options preview. The five loop.

BT.SAMPLES = {
    { spellName = "Shadow Crash", iconFileID = 136201, at = 2.4, tone = { 0.89, 0.325, 0.302 } },
    { spellName = "Tank Slam", iconFileID = 132357, at = 8, tone = { 0.416, 0.627, 0.878 }, role = "TANK" },
    { spellName = "Void Rupture", iconFileID = 136197, at = 15, tone = { 0.89, 0.325, 0.302 } },
    { spellName = "Summon Adds", iconFileID = 136221, at = 27, tone = { 0.773, 0.6, 0.384 } },
    { spellName = "Dark Pulse", iconFileID = 136202, at = 41, tone = { 0.773, 0.6, 0.384 } },
}
BT.LOOP = 45

-- still: held at the mock times, for a picture.
function View:Samples(still)
    self:Clear()
    local start = GetTime()
    for i, s in ipairs(BT.SAMPLES) do
        local e = self:Add(-i, { spellName = s.spellName, iconFileID = s.iconFileID }, function()
            if still then return s.at end
            return (s.at - (GetTime() - start)) % BT.LOOP
        end, STATE.Active, false, s)
        for k = 1, 2 do e.roles[k]:SetTexture(nil); e.others[k]:SetTexture(nil) end
        if s.role and self:Cfg().marks ~= false then
            local t = e.roles[1]
            t:SetTexture(DUI.MEDIA .. "roles.png")
            local r = DUI.Widgets.ROLE_COORDS[s.role]
            if r then t:SetTexCoord(r[1], r[2], r[3], r[4]) else t:SetTexture(nil) end
        end
    end
end

-- ---------------------------------------------------------------------

-- samples | live | off: what the track shows now.
local mode
local function listen(on)
    if on == (listener.on == true) then return end
    listener.on = on
    if on then for _, e in ipairs(EVENTS) do listener:RegisterEvent(e) end
    else listener:UnregisterAllEvents() end
end

-- Everything again from the settings: login, a setting, test mode, unlock.
function BT.Refresh()
    if not live then return end
    local on = BT.On()
    local want = on and ((DUI.testMode and DUI.TestPartShown("bosstimeline")) or DUI.Movers.unlocked) and true or false
    listen(on)
    live:Layout()
    local now = want and "samples" or on and "live" or "off"
    if now ~= mode then
        mode, sampling = now, want or nil
        if want then live:Samples() else resync(on) end
    elseif not sampling then
        for _, e in pairs(live.entries) do paintMarks(e) end
    end
    BT.PutAway(EncounterTimeline, on)
    paintShown()
end

function BT.Live() return live end

DUI.On("Login", function()
    if not BT.Available() then return end
    listener:SetScript("OnEvent", onEvent)
    live = BT.New(UIParent, "DaylightUIBossTimeline")
    live.frame:Hide()
    DUI.Movers.Register(live.frame, BT.KEY, "Boss timeline",
        function() return BT.HOME[db().dir] or BT.HOME.vertical end, { active = BT.On })
    DUI.RegisterTestPart("bosstimeline", "Boss timeline", 88, BT.On)
    BT.Refresh()
end)
for _, e in ipairs({ "TestModeChanged", "TestPartChanged", "UnlockChanged", "StyleChanged" }) do DUI.On(e, function() BT.Refresh() end) end
DUI.On("SettingChanged", function(scope, path, value)
    if scope ~= "general" or type(path) ~= "string" or path:sub(1, 13) ~= "bossTimeline." then return end
    if path == "bossTimeline.enabled" and value == true and live then BT.WakeGame("combatWarningsEnabled", "encounterTimelineEnabled") end
    BT.Refresh()
    if path == "bossTimeline.dir" and live then DUI.Movers.Apply(BT.KEY) end
end)
