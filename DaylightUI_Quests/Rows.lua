-- One frame per on-screen block, painted from its layout entry. A frame keeps its
-- block's key while on screen, and the lines inside keep theirs ("title",
-- "obj:2"...), so a repaint only touches what changed and an effect (a count bump,
-- a finished objective's sheen) only plays on its own line. Frames are pooled per
-- kind; a freed frame releases all its lines so it comes back clean for another key.

local _, ns = ...
local DUI = DaylightUI
local Style = DUI.Style
local Layout, Look = ns.Layout, ns.Look

local Rows = {}
ns.Rows = Rows

Rows.TICK = 10
Rows.CHEVRON = 12
Rows.ZONE_CHEVRON = 10
Rows.LIFT = 1          -- how far a hovered quest title moves toward white
Rows.GLOW = DUI.MEDIA .. "glow.png"
Rows.HI_PAD = 2        -- a dragged zone's card past its quests' top and bottom
Rows.HI_PAD_BOTTOM = 5 -- the hover wash below a quest's last line of text (its height already holds the letters' tails); less where the gap is smaller
Rows.GLOW_SIZE = 30    -- glow behind a hovered icon
Rows.GLOW_ALPHA = 0.85
Rows.glowParent = nil  -- the tracker's holder, outside the list (which clips)
Rows.Effects = {}      -- filled in by the motion code; empty means nothing plays

-- Blocks and lines drawn by another file: kind -> { new = fn(f), paint = fn(f, b, look) }
-- for a whole block, kind -> { new = fn(f, l), paint = fn(f, l, ln, b, look, fx) } for a line.
Rows.KINDS, Rows.LINES = {}, {}
Rows.FULL_DIM = 0.75          -- a full bar's green, darker than the green of text

local pools = {}

-- The wash behind a hovered quest: flush with the row at its sides, like every list row's
-- wash, with half the gap above the title and a little room below. Its bottom follows the
-- last line's real text (not the block's height, which is an estimate and ends with the gap
-- to the next quest): a wrapped description and a counted objective got different amounts
-- of air under them. The first paint of a row has no lines yet, so a block's own end stands in.
function Rows.PlaceWash(f, b)
    local gap = b and b.gap or 0
    local last = b and b.lines and b.lines[#b.lines]
    local bottom
    if last then
        local l = f.lines[last.key]
        local label = l and l.label
        -- Painted on every render: the same last line, text, width and font as the
        -- last measured one leave the wash where it is, without measuring again.
        local text, w, font, size, flags
        if label and label.GetText then
            text, w = label:GetText(), label:GetWidth()
            font, size, flags = label:GetFont()
            if DUI.IsSecret(text) or DUI.IsSecret(w) then text = nil end
        end
        local was = f.washAt
        if text and was and was.label == label and was.text == text and was.w == w and was.font == font
            and was.size == size and was.flags == flags and was.gap == gap and was.y == last.y then
            return
        end
        local sh = label and label.GetStringHeight and label:GetStringHeight()
        if type(sh) == "number" and not DUI.IsSecret(sh) and sh > 0 then
            bottom = last.y + sh
            if text then
                was = was or {}
                f.washAt = was
                was.label, was.text, was.w, was.font, was.size, was.flags = label, text, w, font, size, flags
                was.gap, was.y = gap, last.y
            else
                f.washAt = nil
            end
        else
            bottom = last.y + (last.h or 0)
            f.washAt = nil
        end
    else
        f.washAt = nil
    end
    f.hi:ClearAllPoints()
    -- Above, half the gap to the quest before it.
    f.hi:SetPoint("TOPLEFT", f, "TOPLEFT", 0, math.ceil(gap / 2))
    if bottom then
        -- Never into the next quest's title: a compact list's gap is smaller than the pad.
        f.hi:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, -(bottom + math.min(Rows.HI_PAD_BOTTOM, math.max(0, gap - 1))))
    else
        f.hi:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, gap - Rows.HI_PAD_BOTTOM)
    end
end

local function newBlock(kind, parent)
    local f = CreateFrame("Button", nil, parent)
    f.kind, f.lines, f.spare = kind, {}, {}
    f:SetSize(1, 1)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    if kind == "header" then
        f.label = Style.Text(f, 12, nil, ns.MEDIA.font)
        f.count = Style.Text(f, 12, "RIGHT", ns.MEDIA.font)
        f.chevron = f:CreateTexture(nil, "ARTWORK")
        f.chevron:SetTexture(Look.CHEVRON)
        f.chevron:SetSize(Rows.CHEVRON, Rows.CHEVRON)
        f.rule = f:CreateTexture(nil, "ARTWORK")
        f.rule:SetTexture(Look.WHITE)
    elseif kind == "zone" then
        f.label = Style.Text(f, 10, nil, ns.MEDIA.font)
        f.count = Style.Text(f, 10, "RIGHT", ns.MEDIA.font)
        f.chevron = f:CreateTexture(nil, "ARTWORK")
        f.chevron:SetTexture(Look.CHEVRON)
        f.chevron:SetSize(Rows.ZONE_CHEVRON, Rows.ZONE_CHEVRON)
    else
        -- The shared list-row hover wash, as in the quest log: flush with the row at its
        -- sides, half the gap above the title and a little under the last line (Rows.PlaceWash).
        local W = DUI.Win.Parts
        f.hi = f:CreateTexture(nil, "BACKGROUND")
        f.hi:SetTexture(W.WHITE)
        DUI.Palette.Paint(f.hi, "SetVertexColor", W.HI)
        Rows.PlaceWash(f)
        f.hi:Hide()
        for _, name in ipairs({ "ring", "ready", "failed" }) do
            local t = f:CreateTexture(nil, "ARTWORK")
            t:SetSize(Layout.ICON, Layout.ICON)
            t:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -1)
            t:Hide()
            f[name] = t
        end
        f.ring:SetTexture(Look.ICONS.progress)
        f.ready:SetTexture(Look.ICONS.ready)
        f.failed:SetTexture(Look.ICONS.failed)
        local own = Rows.KINDS[kind]
        if own then own.new(f) end
    end
    return f
end

function Rows.Get(kind, parent)
    local list = pools[kind]
    local f = list and table.remove(list)
    if f then f:SetParent(parent) else f = newBlock(kind, parent) end
    f.key, f.block, f.painted, f.state, f.lift, f.hovered = nil, nil, nil, nil, nil, nil
    -- A header's count and title may have been making room for the list's controls
    -- (Tracker.lua), so a reused one starts plain at full alpha.
    if f.countGoal ~= nil then
        f.countGoal = nil
        DUI.Motion.Tween(f.count, 1, 1, 0)
        f.count:SetAlpha(1)
    end
    if f.labelGoal ~= nil then
        f.labelGoal = nil
        DUI.Motion.Tween(f.label, 1, 1, 0)
        f.label:SetAlpha(1)
    end
    f:SetAlpha(1)
    f:Show()
    return f
end

local function parts(l)
    if l.kind == "title" then
        local list = { l.label, l.tag, l.party, l.voice, l.note }
        for _, slot in pairs(l.slots or {}) do list[#list + 1] = slot end
        return list
    end
    -- Only what the line has: a bar has no label, and a gap would end the list there.
    local list = {}
    for _, name in ipairs({ "label", "count", "tick", "bar", "nub", "core" }) do list[#list + 1] = l[name] end
    return list
end

local function putLine(f, l)
    for _, p in ipairs(parts(l)) do p:Hide() end
    if l.sheen then l.sheen:SetAlpha(0) end
    f.spare[l.kind] = f.spare[l.kind] or {}
    table.insert(f.spare[l.kind], l)
end

function Rows.Free(f)
    for key, l in pairs(f.lines) do
        f.lines[key] = nil
        putLine(f, l)
    end
    f:Hide()
    f:ClearAllPoints()
    if f.hi then DUI.Win.Parts.Light(f.hi, false, true) end
    f.key, f.block, f.painted, f.state = nil, nil, nil, nil
    pools[f.kind] = pools[f.kind] or {}
    table.insert(pools[f.kind], f)
end

local function newLine(f, kind)
    local l = { kind = kind }
    if kind == "bar" then
        l.bar = Style.Bar(f, nil, ns.MEDIA.bars.progress)
        l.bar:SetMinMaxValues(0, 100)
        l.bar:SetHeight(Layout.BAR_H)
    else
        l.label = Style.Text(f, 11, nil, ns.MEDIA.font)
        l.label:SetWordWrap(true)
        if kind == "title" then
            l.sheen = Rows.NewSheen(f)   -- gold when the quest becomes ready
            l.tag = Look.NewTag(f)
            Style.SetTextSlot(l.tag.text, ns.MEDIA.font)
            l.party = Look.NewParty(f)
            Style.SetTextSlot(l.party.count, ns.MEDIA.font)
            l.voice = ns.Voice.New(f)
            l.note = Style.Text(f, 11, "RIGHT", ns.MEDIA.font)   -- a world quest's time left
        end
        if kind == "obj" then
            l.count = Style.Text(f, 11, "RIGHT", ns.MEDIA.font)
            l.tick = f:CreateTexture(nil, "ARTWORK")
            l.tick:SetTexture(Look.ICONS.tick)
            l.tick:SetDesaturated(true)
            l.tick:SetSize(Rows.TICK, Rows.TICK)
            l.sheen = Rows.NewSheen(f)
        end
        local own = Rows.LINES[kind]
        if own and own.new then own.new(f, l) end
    end
    return l
end

-- The line for key, and whether it's new to this frame.
local function takeLine(f, key, kind)
    local l = f.lines[key]
    if l then return l, false end
    local spare = f.spare[kind]
    l = spare and table.remove(spare) or newLine(f, kind)
    l.key, l.last, l.going = key, nil, nil
    for _, p in ipairs(parts(l)) do p:SetAlpha(1); p:Show() end
    f.lines[key] = l
    return l, true
end

local function dropLine(f, key, fx)
    local l = f.lines[key]
    f.lines[key] = nil
    if fx and Rows.Effects.LineOut then Rows.Effects.LineOut(f, l, putLine) else putLine(f, l) end
end

local function place(region, f, x, y, w)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
    if w then region:SetWidth(w) end
end

function Rows.TimerText(secs)
    return string.format(DUI.L["%s left"], DUI.FormatClock(math.max(0, secs or 0)))
end

-- l: the title line; room: the title's width. The tag sits right after the title
-- text (after its widest line if the title wraps).
local function paintTag(f, l, ln, look, room)
    local tag = l.tag
    if not Look.PaintTag(tag, look, ln.tag) then return end
    local sw = math.min(Look.Number(l.label:GetStringWidth()) or room, room)
    local lineTop = (look.s.title + Layout.LEADING - Look.TAG_H) / 2
    tag:ClearAllPoints()
    tag:SetPoint("TOPLEFT", f, "TOPLEFT", Layout.TITLE_X + sw + Look.TAG_GAP, -(ln.y + math.floor(lineTop + 0.5)))
end

-- Party mark at the right end of the title line, level with its first line.
local function paintParty(f, l, ln, look, animate)
    local lineTop = (look.s.title + Layout.LEADING - Look.TAG_H) / 2
    l.party:ClearAllPoints()
    l.party:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -(ln.y + math.floor(lineTop + 0.5)))
    Look.PaintParty(l.party, ln.party, animate)
end

-- Spoken's Play button at the right end of the title line, before the party mark
-- and level with its first line. Eases in and out like the mark.
local function paintVoice(f, l, ln, b, look, animate)
    local v = l.voice
    local on = ln.voice == true and b.quest ~= nil and ns.Voice.Bind(v, b.quest.id, b.quest.title)
    local was = v.on == true
    v.on = on or nil
    if on then
        v:ClearAllPoints()
        v:SetPoint("CENTER", f, "TOPRIGHT", -((ln.party and Layout.PARTY_W or 0) + Layout.VOICE_W / 2),
            -(ln.y + math.floor((look.s.title + Layout.LEADING) / 2 + 0.5)))
        v:Show()
        if was or not animate then v:SetAlpha(f.dim or 1)
        else DUI.Motion.Fade(v, 0, f.dim or 1, DUI.Motion.FAST) end
    elseif was and animate and v:IsShown() then
        DUI.Motion.Fade(v, v:GetAlpha(), 0, DUI.Motion.FAST)
        C_Timer.After(DUI.Motion.FAST, function() if not v.on then v:Hide() end end)
    else
        v:Hide()
    end
end

-- Other addons' slots (DaylightUI.API's AddQuestSlot): a plain frame each, at the
-- right end of the title line before the Play button and party mark, as tall as
-- the title's first line. Made once per line and key, handed to the addon's draw
-- after every layout; a slot this quest doesn't show is hidden.
local function paintSlots(f, l, ln, b, look)
    local R = DUI.APIReport
    local want = {}
    local right = (ln.party and Layout.PARTY_W or 0) + (ln.voice and Layout.VOICE_W or 0)
    local h = math.floor(look.s.title + Layout.LEADING + 0.5)
    for _, s in ipairs(ln.slots or {}) do
        l.slots = l.slots or {}
        local slot = l.slots[s.key]
        if not slot then
            slot = CreateFrame("Frame", nil, f)
            l.slots[s.key] = slot
        end
        want[s.key] = true
        right = right + Layout.SLOT_GAP
        slot:ClearAllPoints()
        slot:SetPoint("TOPRIGHT", f, "TOPRIGHT", -right, -ln.y)
        slot:SetSize(s.w, h)
        slot:SetAlpha(f.dim or 1)
        slot:Show()
        right = right + s.w
        local ok = b.quest ~= nil and type(R) == "table" and R.QuestSlotDraw and R.QuestSlotDraw(s.key, slot, b.quest)
        if not ok then slot:Hide() end
    end
    for key, slot in pairs(l.slots or {}) do
        if not want[key] then slot:Hide() end
    end
end

local function paintTimer(l, secs, look)
    l.label:SetText(Rows.TimerText(secs))
    l.label:SetTextColor(Look.Color(look, (secs or 0) < 60 and "timerUrgent" or "timer"))
end
Rows.PaintTimer = paintTimer      -- l: anything with a .label (the journal's page too)

function Rows.SetTimer(f, secs, look)
    local l = f.lines.timer
    if l then paintTimer(l, secs, look) end
end

-- Objective text color (objColors): plain = the tracker's colors, done = green
-- once done, count = red to green by progress (Tips.Progress).
function Rows.ObjColor(look, o)
    local mode = look.db and look.db.objColors
    if mode == "count" and (o.kind == "count" or o.kind == "bar" or o.done) then
        local c = o.done and DUI.Tips.GOOD or (o.kind == "bar" and DUI.Tips.Progress(o.pct, 100) or DUI.Tips.Progress(o.have, o.need))
        return c[1], c[2], c[3]
    end
    if (mode == "done" or mode == "count") and o.done then
        local c = Style.INK.GOOD
        return c[1], c[2], c[3]
    end
    return Look.Color(look, o.done and "done" or "objective")
end

-- Dims a block's text and icons (the hover dim). The frame's own alpha is left to
-- the list's motion.
function Rows.Dim(f, a)
    f.dim = a
    for _, l in pairs(f.lines) do
        for _, p in ipairs(parts(l)) do
            if p.SetAlpha then p:SetAlpha(a) end
        end
    end
    for _, name in ipairs({ "ring", "ready", "failed" }) do
        if f[name] then f[name]:SetAlpha(a) end
    end
end

local function paintNote(f, l, ln, b, look)
    l.note:SetShown(ln.note ~= nil)
    if not ln.note then return end
    Style.SetTextSize(l.note, look.s.objective)
    l.note:ClearAllPoints()
    l.note:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(ln.party and Layout.PARTY_W or 0), -ln.y)
    l.note:SetText(ln.note)
    l.note:SetTextColor(Look.Color(look, b.quest and b.quest.urgent and "timerUrgent" or "timer"))
end

local function paintLine(f, l, ln, b, look, fx)
    local W, s = look.width, look.s
    local own = Rows.LINES[ln.kind]
    if own then return own.paint(f, l, ln, b, look, fx) end
    if ln.kind == "title" then
        Style.SetTextSize(l.label, s.title)
        l.label:SetText(ln.text)
        local room = Layout.TitleRoom(W, ln.tag, ln.party, ln.voice, ln.slots, ln.note)
        place(l.label, f, Layout.TITLE_X, ln.y, room)
        paintTag(f, l, ln, look, room)
        paintParty(f, l, ln, look, fx and l.last ~= nil)
        paintVoice(f, l, ln, b, look, fx and l.last ~= nil)
        paintSlots(f, l, ln, b, look)
        paintNote(f, l, ln, b, look)
        local r, g, bl
        if b.quest then r, g, bl = Look.TitleColor(look, b.quest)
        elseif b.soft or (b.ach and b.ach.track) then local c = Style.INK.TEXT; r, g, bl = c[1], c[2], c[3]
        else r, g, bl = Look.Color(look, "header") end
        if fx and l.last and Rows.Effects.TitleColor then
            Rows.Effects.TitleColor(f, l, l.last, { r, g, bl })
        else
            l.label:SetTextColor(r, g, bl)
        end
        l.last = { r, g, bl }
    elseif ln.kind == "obj" then
        local o = ln.obj
        local counted = o.kind ~= "text"
        Style.SetTextSize(l.label, s.objective)
        l.label:SetText(o.text)
        place(l.label, f, Layout.OBJ_X, ln.y, W - Layout.OBJ_X - (counted and Layout.COUNT_W or 0))
        l.label:SetTextColor(Rows.ObjColor(look, o))
        Style.SetTextSize(l.count, s.objective)
        l.count:ClearAllPoints()
        l.count:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -ln.y)
        -- The count rolls to its new number (only the digits that changed move); a
        -- line reused for another objective is written at once.
        DUI.Motion.Roll(l.count, o.kind == "count" and (o.have .. "/" .. (o.range or o.need)) or (o.kind == "bar" and (o.pct .. "%")) or "",
            nil, tostring(f.key) .. tostring(l.key))
        l.count:SetTextColor(Look.Color(look, "count"))
        l.count:SetShown(counted and not o.done)
        l.tick:ClearAllPoints()
        l.tick:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -(ln.y + 2))
        l.tick:SetVertexColor(Look.Color(look, "tick"))
        l.tick:SetShown(o.done)
        if fx and l.last and Rows.Effects.Objective then Rows.Effects.Objective(f, l, l.last, o, look) end
        l.last = { have = o.have, done = o.done, pct = o.pct }
    elseif ln.kind == "bar" then
        place(l.bar, f, ln.x or Layout.OBJ_X, ln.y, W - (ln.x or Layout.OBJ_X))
        Look.PaintBar(l.bar, look)
        if ln.full then   -- a key's enemy forces, all in
            local c, k = Style.INK.GOOD, Rows.FULL_DIM
            local r, g, bl = c[1] * k, c[2] * k, c[3] * k
            Style.SetBarGradient(l.bar, false)
            Style.ClearBarStops(l.bar)
            Style.SetBarColor(l.bar, r, g, bl)
            -- Over whatever sweep the accent left on the fill.
            Style.Gradient(l.bar:GetStatusBarTexture(), "HORIZONTAL", r, g, bl, 1, r, g, bl, 1)
        end
        if fx and l.last and l.last.pct ~= ln.pct and Rows.Effects.Bar then
            Rows.Effects.Bar(f, l, l.last.pct, ln.pct)
        else
            l.bar:SetValue(ln.pct)
        end
        l.last = { pct = ln.pct }
    else
        Style.SetTextSize(l.label, s.objective)
        place(l.label, f, Layout.OBJ_X, ln.y, W - Layout.OBJ_X)
        if ln.kind == "timer" then
            paintTimer(l, b.quest and b.quest.timer, look)
        else
            l.label:SetText(ln.text)
            if ln.kind == "popup" then Style.InkText(l.label, "pop")   -- what a click does, in the accent
            else l.label:SetTextColor(Look.Color(look, ln.kind == "failed" and "failed" or "objective")) end
        end
    end
end

local function turnChevron(f, b)
    if Rows.Effects.Chevron and f.painted then
        Rows.Effects.Chevron(f, b.folded)
    else
        f.chevronTurn = b.folded and math.pi / 2 or 0
        f.chevron:SetRotation(f.chevronTurn)
    end
end

-- The Quests header's filter, when the option puts it under the line: All / This zone
-- side by side on the right, as Daylight UI's own words. A word is a W.Link (quiet, the
-- accent and a growing line on hover); the one showing is a W.Tab (lit, its line grown
-- in when picked). Made when a header first has one; a header without it hides them.
Rows.FILTER_PAD = 4   -- each side of a word
Rows.FILTER_SEP = 8   -- the slash between the two
local function filterWord(parent, text, id)
    local w = { id = id, text = text }
    w.link = DUI.Widgets.Link(parent, 10)
    w.link.SetLabel(text)
    w.link:SetScript("OnClick", function() ns.Tracker.PickFilter(id) end)
    w.tab = DUI.Widgets.Tab(parent, text, { size = 10, under = 2 })
    w.tab:SetScript("OnClick", function() ns.Tracker.PickFilter(id) end)
    return w
end

local function paintFilter(f, b, look)
    local words = f.filterWords
    if not b.filter then
        if words then for _, w in ipairs(words) do w.link:Hide(); w.tab:Hide() end; f.sep:Hide() end
        return
    end
    if not words then
        words = { filterWord(f, ALL or DUI.L["All"], "all"), filterWord(f, DUI.L["This zone"], "zone") }
        f.filterWords = words
        f.sep = Style.Text(f, 10, "CENTER", ns.MEDIA.font)
        f.sep:SetText("/")
        DUI.Palette.Paint(f.sep, "SetTextColor", Style.INK.OFF, 1)
    end
    local size, wordH = look.s.zone, look.s.zone + 4
    Style.SetTextSize(f.sep, size)
    f.sep:SetWidth(Rows.FILTER_SEP)
    f.sep:ClearAllPoints()
    f.sep:Show()
    local y = Layout.HEADER_TOP + b.textH + Layout.HEADER_PAD + Layout.HEADER_LINE + 3
    local right = f
    for i = #words, 1, -1 do
        local w = words[i]
        Style.SetTextSize(w.link.text, size)
        Style.SetTextSize(w.tab.text, size)
        local picked = b.filter == w.id
        w.link:SetShown(not picked)
        w.tab:SetShown(picked)
        w.on = picked and w.tab or w.link
        w.link.SetLabel(w.text)
        w.tab.FitWidth(0, 1)
        for _, h in ipairs({ w.link, w.tab }) do
            h:SetHeight(wordH)
            h:ClearAllPoints()
            if i == #words then h:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Rows.FILTER_PAD, -y)
            else h:SetPoint("RIGHT", f.sep, "LEFT", 0, 0) end
        end
        -- The line grows in when the player picks it, not when a row is repainted.
        w.tab.Pick(picked, picked and f.painted == true and w.shown == false)
        w.shown = picked
    end
    -- From the copy that shows: a hidden one's width can't be relied on.
    f.sep:SetPoint("RIGHT", words[#words].on, "LEFT", 0, 0)
end

-- A dungeon's line: a piece per boss (b.parts = { done, all }), each filling as one dies.
Rows.PART_GAP, Rows.PART_H = 3, 3
local function paintParts(f, b, look, y)
    f.parts = f.parts or {}
    local all, done = b.parts and b.parts.all or 0, b.parts and b.parts.done or 0
    local w = all > 0 and math.max(1, (look.width - (all - 1) * Rows.PART_GAP) / all) or 0
    for i = 1, math.max(all, #f.parts) do
        local p = f.parts[i]
        if not p then
            p = CreateFrame("Frame", nil, f)
            p.back = p:CreateTexture(nil, "BACKGROUND")
            p.back:SetTexture(Look.WHITE)
            p.back:SetAllPoints()
            p.fill = p:CreateTexture(nil, "ARTWORK")
            p.fill:SetTexture(Look.WHITE)
            p.fill:SetPoint("TOPLEFT")
            p.fill:SetPoint("BOTTOMLEFT")
            f.parts[i] = p
        end
        p:SetShown(i <= all)
        local on = i <= done and i <= all
        local key = "quests:part" .. i
        if on then
            local r, g, bl = Look.At(look, "headerLine", (i - 0.5) / all)
            p.fill:SetVertexColor(r, g, bl, 0.9)
            -- Only a piece that was empty on this same line eases; the rest stand.
            if f.painted and p.on == false then
                DUI.Motion.Tween(key, 0.01, w, DUI.Motion.SLOW, function(v) p.fill:SetWidth(v) end)
            elseif not DUI.Motion.Running(key) or p.w ~= w then
                DUI.Motion.Tween(key, w, w, 0, function(v) p.fill:SetWidth(v) end)
            end
        end
        if i <= all then
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (w + Rows.PART_GAP), -y)
            p:SetSize(w, Rows.PART_H)
            DUI.Palette.Paint(p.back, "SetVertexColor", Style.BAND_LIT, 0.9)
        end
        p.fill:SetShown(on)
        p.on, p.w = on, w
    end
end

local function paintHeader(f, b, look)
    local s = look.s
    Style.SetTextSize(f.label, s.header)
    Look.PaintText(f.label, look, "header", DUI.Style.Upper(b.label))
    f.label:ClearAllPoints()
    f.label:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -Layout.HEADER_TOP)
    Style.SetTextSize(f.count, s.header)
    DUI.Win.Parts.Count(f.count, b.count, b.key)   -- the log's n/max and a folded zone's count roll
    if b.ink then Style.InkText(f.count, b.ink) else f.count:SetTextColor(Look.Color(look, "done")) end
    f.count:ClearAllPoints()
    f.count:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(Rows.CHEVRON + 4), -Layout.HEADER_TOP)
    f.chevron:ClearAllPoints()
    f.chevron:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -1 - Layout.HEADER_TOP)
    Rows.LightChevron(f, false, true)
    turnChevron(f, b)
    Look.PaintTexture(f.rule, look, "headerLine", 0.9)
    f.rule:ClearAllPoints()
    local y = Layout.HEADER_TOP + b.textH + Layout.HEADER_PAD
    f.rule:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
    f.rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -y)
    f.rule:SetHeight(Layout.HEADER_LINE)
    f.rule:SetShown(b.parts == nil)
    if b.parts or f.parts then paintParts(f, b, look, y) end
    paintFilter(f, b, look)
end

local function paintZone(f, b, look)
    Style.SetTextSize(f.label, look.s.zone)
    Look.PaintText(f.label, look, "zone", DUI.Style.Upper(b.label))
    place(f.label, f, Layout.TITLE_X, Layout.ZONE_TOP, look.width - Layout.TITLE_X - 30)
    -- A folded zone keeps its arrow and quest count; an open one only shows the arrow
    -- on hover. A row's first paint sets this instantly, so a new or reused row never
    -- fades out an arrow it shouldn't have.
    f.chevron:ClearAllPoints()
    f.chevron:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -Layout.ZONE_TOP)
    Rows.ShowChevron(f, b.folded or f.hovered == true, not f.painted)
    if not f.hovered then Rows.LightChevron(f, false, true) end
    turnChevron(f, b)
    Style.SetTextSize(f.count, look.s.zone)
    DUI.Win.Parts.Count(f.count, b.count, b.key)   -- the log's n/max and a folded zone's count roll
    f.count:SetTextColor(Look.Color(look, "done"))
    f.count:ClearAllPoints()
    f.count:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(Rows.CHEVRON + 4), -Layout.ZONE_TOP)
    f.count:SetShown(b.folded == true)
end

-- A pop-up (the client's list): an accent "!" in the icon's place, an accent edge
-- on the left and a faint wash fading to the right. Made the first time a row
-- shows one, hidden on rows that don't.
Rows.POPUP_EDGE = 2
Rows.POPUP_WASH = 0.14
local function paintPopup(f, on)
    if not on then
        if f.bang then f.bang:Hide(); f.edge:Hide(); f.wash:Hide() end
        return
    end
    if not f.bang then
        f.bang = Style.Text(f, Style.SIZE.body, "CENTER")
        f.bang:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        f.bang:SetWidth(Layout.ICON)
        f.edge = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        f.edge:SetTexture(Look.WHITE)
        f.edge:SetPoint("TOPRIGHT", f, "TOPLEFT", -3, Rows.HI_PAD)
        f.edge:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", -3, -Rows.HI_PAD)
        f.wash = f:CreateTexture(nil, "BACKGROUND")
        f.wash:SetTexture(Look.WHITE)
        f.wash:SetPoint("TOPLEFT", f, "TOPLEFT", -3, Rows.HI_PAD)
        f.wash:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, -Rows.HI_PAD)
    end
    f.edge:SetWidth(DUI.Pixel.Px(f, Rows.POPUP_EDGE))
    Style.PaintAccentText(f.bang, "!")
    Style.PaintAccent(f.edge, 1, "VERTICAL")
    local r, g, b = Style.Accent()
    f.wash:SetGradient("HORIZONTAL", CreateColor(r, g, b, Rows.POPUP_WASH), CreateColor(r, g, b, 0))
    f.bang:Show(); f.edge:Show(); f.wash:Show()
end

local function paintBlock(f, b, look, opts, events)
    local q = b.quest
    local state = b.state
    if q then state = q.state end
    paintPopup(f, state == "popup")
    f.ring:SetShown(state == "active")
    f.ring:SetVertexColor(unpack(Look.RING))
    f.ready:SetShown(state == "ready")
    f.ready:SetVertexColor(Look.Color(look, "ready"))
    f.failed:SetShown(state == "failed")
    f.failed:SetVertexColor(Look.Color(look, "failed"))
    if q and q.focus and state ~= "failed" then Look.PaintFocus(state == "ready" and f.ready or f.ring, look) end
    if opts.fx and f.painted and q and f.state ~= "ready" and state == "ready" then
        events.ready = true
        if Rows.Effects.Ready then Rows.Effects.Ready(f, look) end
    end
    f.state = state
    local keep = {}
    for _, ln in ipairs(b.lines) do
        keep[ln.key] = true
        if not (opts.inPlace and not f.lines[ln.key]) then
            local l, fresh = takeLine(f, ln.key, ln.kind)
            paintLine(f, l, ln, b, look, opts.fx and f.painted and not fresh)
            if fresh and opts.fx and f.painted and Rows.Effects.LineIn then Rows.Effects.LineIn(f, l) end
        end
    end
    if not opts.inPlace then
        for key in pairs(f.lines) do
            if not keep[key] then dropLine(f, key, opts.fx) end
        end
    end
end

-- What a paint reports (events.ready), one table reused: callers read it at once.
local NO_OPTS, events = {}, {}
function Rows.Paint(f, b, look, opts)
    opts = opts or NO_OPTS
    events.ready = nil
    f.key, f.block = b.key, b
    f:SetHeight(math.max(1, b.h))
    if b.kind == "header" then paintHeader(f, b, look)
    elseif b.kind == "zone" then paintZone(f, b, look)
    elseif Rows.KINDS[b.kind] then Rows.KINDS[b.kind].paint(f, b, look)
    else paintBlock(f, b, look, opts, events); Rows.PlaceWash(f, b) end
    f.painted = true
    Rows.look = look
    if f.lift then Rows.Lift(f, f.lift) end   -- currently hovered
    return events
end

-- Moves a quest title p of the way to its lifted color (0 = as painted).
function Rows.Lift(f, p)
    f.lift = p > 0 and p or nil
    for _, l in pairs(f.lines) do
        if l.kind == "title" and l.last then
            local c = l.last
            local k = Rows.LIFT * p
            l.label:SetTextColor(c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k)
        end
    end
end

-- Glow behind the hovered icon. One for the whole list, on its own frame above the
-- list's (the list clips and the icons sit on its left edge). Its strength lives in
-- its color: on this client a texture's alpha and its color's alpha are the same
-- value, so painting the color sets it too.
local glow, glowAlpha = nil, 0
function Rows.Glow()
    if not glow then
        local host = CreateFrame("Frame", nil, Rows.glowParent or UIParent)
        host:SetAllPoints()
        host:SetFrameLevel(host:GetFrameLevel() + 20)
        glow = host:CreateTexture(nil, "ARTWORK")
        glow:SetTexture(Rows.GLOW)
        glow:SetBlendMode("ADD")
        glow:SetSize(Rows.GLOW_SIZE, Rows.GLOW_SIZE)
        glow:Hide()
    end
    return glow
end

local function setGlow(a)
    glowAlpha = a
    local g = Rows.Glow()
    if a <= 0 then g:Hide(); return end
    Look.PaintFocus(g, Rows.look, a)
    g:Show()
end

local function iconOf(f)
    if f.ready:IsShown() then return f.ready end
    if f.failed:IsShown() then return f.failed end
    return f.ring
end

-- Hover. On a quest, on = "icon" lights its icon, any other true value lifts its
-- title, false does neither. On a header or zone name: its chevron.
function Rows.Hover(f, on)
    local Motion = DUI.Motion
    if f.ring then
        DUI.Win.Parts.Light(f.hi, on and true or false)
        local key = "quests:lift:" .. tostring(f)
        Motion.Tween(key, f.lift or 0, (on and on ~= "icon") and 1 or 0, Motion.FAST, function(p) Rows.Lift(f, p) end)
        local g = Rows.Glow()
        if on == "icon" then
            g.owner = f
            g:ClearAllPoints()
            g:SetPoint("CENTER", iconOf(f), "CENTER")
            Motion.Tween("quests:glow", glowAlpha, Rows.GLOW_ALPHA, Motion.FAST, setGlow)
        elseif g.owner == f then
            g.owner = nil
            Motion.Tween("quests:glow", glowAlpha, 0, Motion.FAST, setGlow)
        end
    elseif f.chevron then
        if f.kind == "zone" then
            f.hovered = on and true or nil
            Rows.ShowChevron(f, on or (f.block ~= nil and f.block.folded == true))
        end
        Rows.LightChevron(f, on)
    end
end

-- A zone's arrow eases in and out with the mouse (FAST). now: set instantly (a
-- row's first paint).
function Rows.ShowChevron(f, on, now)
    DUI.Motion.AlphaTo(f.chevron, on and 1 or 0, now and 0 or DUI.Motion.FAST, true)
end

-- A hovered arrow warms to the accent and cools back (FAST). now: instantly (a repaint).
function Rows.LightChevron(f, on, now)
    local r, g, b
    if on then r, g, b = Style.Accent() else r, g, b = unpack(Look.CHEVRON_COLOR) end
    local c = f.chevronColor
    if now or not c then
        if c then DUI.Motion.Tween(c, 0, 0, 0) else c = {}; f.chevronColor = c end
        c[1], c[2], c[3] = r, g, b
        f.chevron:SetVertexColor(r, g, b)
        return
    end
    local fr, fg, fb = c[1], c[2], c[3]
    DUI.Motion.Tween(c, 0, 1, DUI.Motion.FAST, function(k)
        c[1], c[2], c[3] = fr + (r - fr) * k, fg + (g - fg) * k, fb + (b - fb) * k
        DUI.Palette.Paint(f.chevron, "SetVertexColor", c, 1)
    end)
end

-- Effects: each plays only for the line or block whose own state changed.

local Motion = DUI.Motion
local E = Rows.Effects

-- A soft band of the accent (or a given color) that sweeps across a line as it fades.
function Rows.NewSheen(f)
    local s = CreateFrame("Frame", nil, f)
    s:SetSize(60, 14)
    s:SetAlpha(0)
    s.left = s:CreateTexture(nil, "OVERLAY")
    s.left:SetTexture(Look.WHITE)
    s.left:SetPoint("TOPLEFT"); s.left:SetPoint("BOTTOMLEFT"); s.left:SetWidth(30)
    s.right = s:CreateTexture(nil, "OVERLAY")
    s.right:SetTexture(Look.WHITE)
    s.right:SetPoint("TOPRIGHT"); s.right:SetPoint("BOTTOMRIGHT"); s.right:SetWidth(30)
    local g = s:CreateAnimationGroup()
    s.move = g:CreateAnimation("Translation")
    s.move:SetDuration(0.6)
    s.move:SetSmoothing("OUT")
    local fade = g:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(0.6)
    fade:SetSmoothing("IN")
    g:SetScript("OnFinished", function() s:SetAlpha(0) end)
    s.anim = g
    return s
end

function Rows.Sheen(l, f, r, g, b)
    if not Motion.On() or not l.sheen then return end
    local s = l.sheen
    if not r then r, g, b = Style.Accent() end
    if CreateColor then
        s.left:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 0.55))
        s.right:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.55), CreateColor(r, g, b, 0))
    end
    s:ClearAllPoints()
    s:SetPoint("TOPLEFT", l.label, "TOPLEFT", -4, 1)
    local w = f:GetWidth()
    s.move:SetOffset((type(w) == "number" and w or 200) * 0.6, 0)
    s:SetAlpha(1)
    s.anim:Stop()
    s.anim:Play()
end

local function lerpColor(fs, from, to, dur, key)
    Motion.Tween(key, 0, 1, dur, function(p)
        fs:SetTextColor(from[1] + (to[1] - from[1]) * p, from[2] + (to[2] - from[2]) * p, from[3] + (to[3] - from[3]) * p)
    end)
end

function E.Objective(f, l, last, o, look)
    if o.done and not last.done then
        Rows.Sheen(l, f)
        Motion.Pop(l.tick, 0.6, Motion.NORMAL)
        lerpColor(l.label, { Look.Color(look, "objective") }, { Rows.ObjColor(look, o) }, Motion.SLOW, "quests:obj:" .. tostring(f.key) .. l.key)
    end
end

function E.TitleColor(f, l, from, to)
    if from[1] == to[1] and from[2] == to[2] and from[3] == to[3] then
        DUI.Palette.Paint(l.label, "SetTextColor", to, 1)
        return
    end
    lerpColor(l.label, from, to, Motion.SLOW, "quests:title:" .. tostring(f.key))
end

function E.Ready(f, look)
    Motion.Pop(f.ready, 0.6, Motion.NORMAL)
    local title = f.lines.title
    if title and look then Rows.Sheen(title, f, Look.Color(look, "ready")) end
end

function E.Bar(f, l, from, to)
    Motion.Tween("quests:bar:" .. tostring(f.key) .. l.key, from or 0, to, Motion.SLOW, function(v) l.bar:SetValue(v) end)
end

function E.LineIn(f, l)
    for _, p in ipairs(parts(l)) do
        if p:IsShown() then Motion.Fade(p, 0, 1, Motion.NORMAL) end
    end
end

function E.LineOut(f, l, put)
    if not Motion.On() then put(f, l); return end
    l.going = (l.going or 0) + 1
    local token = l.going
    for _, p in ipairs(parts(l)) do
        if p:IsShown() then Motion.Fade(p, p:GetAlpha(), 0, Motion.NORMAL) end
    end
    C_Timer.After(Motion.NORMAL, function() if l.going == token then put(f, l) end end)
end

function E.Chevron(f, folded)
    local from = f.chevronTurn or 0
    local to = folded and math.pi / 2 or 0
    f.chevronTurn = to
    Motion.Tween("quests:chevron:" .. tostring(f.key), from, to, Motion.NORMAL, function(v) f.chevron:SetRotation(v) end)
end

-- ---------------------------------------------------------------------
-- Linking while the game has chat locked
-- ---------------------------------------------------------------------

-- In a dungeon, a battleground or a boss fight the game refuses a chat line an
-- addon wrote in, so a row can't put its link there itself. A line the game's own
-- link click wrote in still goes out. So while the link keys are held with a chat
-- box open, the quest (or quest item) under the mouse gets its real link laid
-- unseen over it, on a frame from the game's InlineHyperlinkFrameTemplate: the
-- click lands on that and the game does the linking. The link goes into the chat
-- box as its text reads, so the text stays as it is and the frame is scaled up
-- until it covers the row. Nothing runs unless the keys are held in a lockdown.
local linker = CreateFrame("Frame")
Rows.linker = linker
Rows.LINK_SPARE = 1.1   -- how far past the row's edges the link reaches

local function linkOf(f)
    if type(f) ~= "table" or (f.IsForbidden and f:IsForbidden()) then return nil end
    local q = type(f.block) == "table" and f.block.quest or f.quest
    if type(q) == "table" then
        if q.popup or type(q.id) ~= "number" or type(GetQuestLink) ~= "function" then return nil end
        return GetQuestLink(q.id)
    end
    local name = f.questID and f.GetName and f:GetName()
    if type(name) == "string" and string.find(name, "^DaylightUIQuestItem") then return f.link end
    return nil
end

local function linkKeysHeld()
    local keys = DUI.Win.ClickPrefix("CHATLINK")
    if not keys then return false end
    local function asked(key) return string.find(keys, key, 1, true) ~= nil end
    return asked("shift-") == (IsShiftKeyDown() == true) and asked("ctrl-") == (IsControlKeyDown() == true)
        and asked("alt-") == (IsAltKeyDown() == true)
end

local function chatOpen()
    local U = ChatFrameUtil
    return type(U) == "table" and type(U.GetActiveWindow) == "function" and U.GetActiveWindow() ~= nil
end

local function coverOff()
    local o = Rows.linkOver
    if o then o.host = nil; o:Hide() end
end

local function cover(host, link)
    local o = Rows.linkOver
    if not o then
        o = CreateFrame("Frame", nil, UIParent, "InlineHyperlinkFrameTemplate")
        o:EnableMouse(false)   -- only the link takes the click
        o:SetAlpha(0)
        o.text = Style.Text(o, Style.SIZE.body, "CENTER")
        o.text:SetPoint("CENTER")
        o.text.english = true  -- the game's link, nothing to translate
        -- Hovering the link is hovering the row.
        local function pass(script)
            return function()
                local fn = o.host and o.host:GetScript(script)
                if fn then DUI.SafeCall(fn, o.host) end
            end
        end
        o:SetScript("OnHyperlinkEnter", pass("OnEnter"))
        o:SetScript("OnHyperlinkLeave", pass("OnLeave"))
        Rows.linkOver = o
    end
    o.host = host
    o.text:SetText(link)
    local ratio = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local w, h = host:GetWidth() * ratio, host:GetHeight() * ratio
    local tw, th = math.max(1, o.text:GetStringWidth()), math.max(1, o.text:GetStringHeight())
    o:SetScale(math.max(w / tw, h / th, 0.1) * Rows.LINK_SPARE)
    o:SetSize(tw, th)
    o:ClearAllPoints()
    o:SetPoint("CENTER", host, "CENTER")
    o:SetFrameStrata(host:GetFrameStrata())
    o:SetFrameLevel(math.min(host:GetFrameLevel() + 20, 9999))
    o:Show()
end

local function followMouse()
    if not (linkKeysHeld() and DUI.Pad.Lockdown()) then
        linker:SetScript("OnUpdate", nil)
        return coverOff()
    end
    if not chatOpen() then return coverOff() end
    local o = Rows.linkOver
    local host = o and o.host
    if host and host:IsVisible() and host:IsMouseOver() then return end
    coverOff()
    for _, f in ipairs(type(GetMouseFoci) == "function" and GetMouseFoci() or {}) do
        local link = linkOf(f)
        if type(link) == "string" then return cover(f, link) end
    end
end

linker:RegisterEvent("MODIFIER_STATE_CHANGED")
linker:SetScript("OnEvent", function()
    if linkKeysHeld() and DUI.Pad.Lockdown() then
        linker:SetScript("OnUpdate", function() DUI.SafeCall(followMouse) end)
    end
    if linker:GetScript("OnUpdate") then DUI.SafeCall(followMouse) end
end)

-- What plugins get for a quest row (DaylightUI.API Paint, kind "questrow"): title,
-- objectives in order, bar and state icon. The item button is secure and not
-- included. Painted back on the list's next layout.
if DUI.APIReport then
    DUI.APIReport.Parts("questrow", function(f)
        local title = f.lines.title and f.lines.title.label
        local objectives, bar = {}, nil
        for _, ln in ipairs(f.block and f.block.lines or {}) do
            local l = f.lines[ln.key]
            if l and l.kind == "bar" then bar = bar or l.bar
            elseif l and l.kind ~= "title" and l.label then objectives[#objectives + 1] = l.label end
        end
        local icon = f.ring
        if f.ready and f.ready:IsShown() then icon = f.ready elseif f.failed and f.failed:IsShown() then icon = f.failed end
        return { title = title, objectives = objectives, bar = bar, icon = icon }
    end)
    DUI.APIReport.Repainter("questrow", function()
        if ns.Tracker and ns.Tracker.Queue then ns.Tracker.Queue(false) end
    end, true)
end
