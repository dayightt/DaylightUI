-- Retail's gear rows: the name, the upgrade track with the item level and gems,
-- the enchant, and what is missing, with a soft wash behind a row that needs
-- something. The icon, its outline and its clicks stay with Slots.lua.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.GearRow = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style

local GearRow = {}
ns.GearRow = GearRow

GearRow.MIN = 11            -- the smallest a long line shrinks to
GearRow.LEADING, GearRow.BETWEEN = 1.12, 1
GearRow.SOCKET, GearRow.SOCKET_GAP, GearRow.SOCKETS_FROM = 15, 4, 7
GearRow.ICON_SOCKET, GearRow.ICON_SOCKET_GAP = 16, 2
GearRow.ALERT_ICON, GearRow.ALERT_GAP, GearRow.ALERT_OUT = 16, 5, 4
GearRow.BADGE = 19
GearRow.WASH_W, GearRow.WASH_W_LOW = 242, 199   -- behind a side slot, behind a weapon
GearRow.WASH_AT = { 0, 0.42, 0.73, 1 }

-- Each stop's color and strength, from the icon outward.
GearRow.WASH = {
    enchant = { { 193, 48, 52, 0.42 }, { 180, 41, 49, 0.23 }, { 163, 47, 56, 0.08 }, { 163, 47, 56, 0 } },
    socket = { { 214, 143, 5, 0.38 }, { 183, 116, 7, 0.22 }, { 167, 106, 6, 0.07 }, { 167, 106, 6, 0 } },
    both = { { 205, 54, 45, 0.47 }, { 205, 116, 24, 0.29 }, { 194, 117, 9, 0.12 }, { 194, 117, 9, 0 } },
}

-- An upgrade track's own color, by the id the game gives beside its name.
local GRAY, GREEN = { 0.72, 0.73, 0.77 }, { 0.44, 0.91, 0.44 }
local BLUE, PURPLE, ORANGE = { 0.34, 0.67, 1 }, { 0.78, 0.52, 1 }, { 1, 0.61, 0.24 }
GearRow.TRACKS = { [970] = GRAY, [971] = GRAY, [990] = GRAY, [972] = GREEN, [973] = BLUE, [974] = PURPLE, [978] = ORANGE }

GearRow.CRAFTED, GearRow.VENOM = { 1, 0.82, 0.44 }, { 0.66, 0.98, 0.4 }
GearRow.HOLE, GearRow.HOLE_LIT = { 0.49, 0.48, 0.52 }, { 1, 0.74, 0.35 }

local function hex(c) return DUI.Win.Parts.Hex(c) end

-- The words of a slot's second line.
GearRow.LEVEL = { long = "Item level %s", short = "ilvl %s", number = "%s" }
function GearRow.Detail(e, info, cfg, showLevel)
    if ns.Gear.NO_LEVEL[e.key] then return e.label end
    local out = {}
    if info.track and cfg.track ~= "off" then
        local rank = info.rank and (info.rank .. "/" .. info.max)
        local text = cfg.track == "rank" and rank or (rank and info.track .. " " .. rank) or info.track
        out[1] = hex(GearRow.TRACKS[info.trackID] or Style.INK.LABEL) .. text .. "|r"
    end
    if showLevel and e.level then
        out[#out + 1] = string.format(L[GearRow.LEVEL[cfg.level] or GearRow.LEVEL.short], ns.Gear.Value(e.level))
    end
    return table.concat(out, "  ·  ")
end

-- What the row warns about: its kind (the wash) and its words. A warning that is
-- switched off isn't one.
function GearRow.Alert(info, cfg)
    local missing = info.missing and cfg.warnEnchant
    local hole = info.hole and cfg.warnEmpty
    local add = info.add and cfg.warnSocket
    local socket = (hole and L["Empty socket"]) or (add and L["Add socket"]) or nil
    if not missing and not socket then return nil end
    local words = {}
    if missing then words[1] = hex(Style.INK.DAMAGE) .. L["Missing enchant"] .. "|r" end
    if socket then words[#words + 1] = hex(Style.INK.WARN) .. socket .. "|r" end
    return missing and socket and "both" or missing and "enchant" or "socket", table.concat(words, "  ·  "),
        add and not hole and not missing
end

local function white(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(ns.Slots.WHITE)
    return t
end

local function makeSocket(h)
    local s = CreateFrame("Frame", nil, h.icon)
    s:SetFrameLevel(h.icon:GetFrameLevel() + 3)
    s.rim = white(s, "BACKGROUND", 0)
    s.rim:SetAllPoints(s)
    s.dark = white(s, "BORDER", 0)
    s.dark:SetPoint("TOPLEFT", s, "TOPLEFT", 1, -1)
    s.dark:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -1, 1)
    s.dark:SetVertexColor(Style.Warm(0.06, 0.05, 0.07))
    s.hole = white(s, "ARTWORK", 0)
    s.hole:SetPoint("CENTER", s, "CENTER", 0, 0)
    s.hole:SetSize(6, 6)
    s.hole:SetRotation(math.pi / 4)
    s.gem = s:CreateTexture(nil, "ARTWORK", nil, 1)
    s.gem:SetAllPoints(s.dark)
    Style.CropIcon(s.gem)
    s:Hide()
    return s
end

-- Turns a slot from Slots.Make into a gear row.
function GearRow.Build(h, low)
    local W = DUI.Widgets
    local right = h.side == "right"
    h.row = true
    h.washW = low and GearRow.WASH_W_LOW or GearRow.WASH_W
    h.alert = Style.Text(h, Style.SIZE.body, right and "RIGHT" or "LEFT")
    h.alert:SetWordWrap(false)
    h.alertIcon = W.Icon(h, "ui-warning.png", GearRow.ALERT_ICON, Style.INK.WARN, "OVERLAY")
    h.alertIcon:Hide()
    -- Behind the sign when it sits on the icon, whose art can be any color.
    h.alertBack = W.Round(h.icon, "ARTWORK", 7)
    h.alertBack:SetVertexColor(Style.Warm(0.07, 0.07, 0.09, 0.9))
    h.alertBack:SetSize(GearRow.BADGE, GearRow.BADGE)
    h.alertBack:SetPoint("CENTER", h.alertIcon, "CENTER", 0, 0)
    h.alertBack:Hide()
    h.wash = {}
    for i = 1, 3 do
        h.wash[i] = white(h, "BACKGROUND", -4)
        h.wash[i]:Hide()
    end
    h.sockets = {}
    local b = CreateFrame("Frame", nil, h.icon)
    h.badge = b
    b:SetFrameLevel(h.icon:GetFrameLevel() + 3)
    b:SetSize(GearRow.BADGE, GearRow.BADGE)
    local outer, inner = right and "TOPRIGHT" or "TOPLEFT", right and "TOPLEFT" or "TOPRIGHT"
    local x = right and -2 or 2
    b:SetPoint(outer, h.icon, outer, x, -2)
    b.bg = W.Round(b, "BACKGROUND")
    b.bg:SetAllPoints(b)
    b.bg:SetVertexColor(Style.Warm(0.07, 0.07, 0.09, 0.96))
    b.edge = W.Round(b, "BORDER", 0, true)
    b.edge:SetAllPoints(b)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.tex:SetSize(15, 15)
    b:Hide()
    -- The badge has the outer corner, so the wear dot and the enchant mark take the inner one.
    for _, t in ipairs({ h.dot, h.mark }) do
        t:ClearAllPoints()
        t:SetPoint(inner, h.icon, inner, -x, -2)
    end
end

-- The words stand over the model, so the room beside the icon is all theirs.
function GearRow.Layout(h, textW)
    h.textW = textW
    for _, fs in ipairs({ h.name, h.line, h.enchant, h.alert }) do fs:SetWidth(textW) end
    if h.entry and h.cfg then GearRow.Words(h) end
end

local function at(fs, h, x, y)
    local right = h.side == "right"
    local p, edge = right and "RIGHT" or "LEFT", right and "LEFT" or "RIGHT"
    x = x + h.gap
    fs:ClearAllPoints()
    fs:SetPoint("TOP" .. p, h.icon, edge, right and -x or x, y)
end

-- Sizes and spots of the lines that have words. The sizes picked in the options
-- come down together when four lines are taller than the row, and one at a time
-- when a line is wider than its room.
function GearRow.Words(h)
    local cfg = h.cfg
    if not h.names then
        for _, fs in ipairs({ h.name, h.line, h.enchant, h.alert }) do fs:Hide() end
        return
    end
    local scale = tonumber(DUI:Get("general", "fontScale")) or 1
    local lines, tall = {}, 0
    local function add(fs, size, lead, after)
        fs:Show()
        if fs:GetText() == nil or fs:GetText() == "" then fs:Hide(); return end
        lines[#lines + 1] = { fs = fs, size = size, lead = lead or 0, after = after or 0 }
    end
    local inline = cfg.gems == "inline" and h.socketsShown or 0
    local sockets = inline > 0 and GearRow.SOCKETS_FROM + inline * (GearRow.SOCKET + GearRow.SOCKET_GAP) - GearRow.SOCKET_GAP or 0
    add(h.name, cfg.size.name)
    add(h.line, cfg.size.level, 0, sockets)
    add(h.enchant, cfg.size.enchant)
    add(h.alert, cfg.size.alert, GearRow.ALERT_ICON + GearRow.ALERT_GAP - GearRow.ALERT_OUT)
    local function height()
        local sum = (#lines - 1) * GearRow.BETWEEN
        for _, l in ipairs(lines) do sum = sum + l.size * scale * GearRow.LEADING end
        return sum
    end
    local room = ns.CharacterPage.ROW - 1
    tall = height()
    while tall > room do
        local top = 0
        for _, l in ipairs(lines) do top = math.max(top, l.size) end
        if top <= 8 then break end
        for _, l in ipairs(lines) do if l.size == top then l.size = l.size - 1 end end
        tall = height()
    end
    local y = tall / 2
    for _, l in ipairs(lines) do
        local fs, width = l.fs, h.textW - l.lead - l.after
        Style.SetTextSize(fs, l.size)
        local wide = ns.Slots.Natural(fs)
        while cfg.fit and wide > width and l.size > GearRow.MIN do
            l.size = l.size - 1
            Style.SetTextSize(fs, l.size)
            wide = ns.Slots.Natural(fs)
        end
        fs:SetWidth(width)
        at(fs, h, l.lead, y)
        local mid = y - l.size * scale * GearRow.LEADING / 2
        if fs == h.line then GearRow.PlaceSockets(h, math.min(wide, width), mid) end
        if fs == h.alert then
            local right = h.side == "right"
            local x = h.gap - GearRow.ALERT_OUT
            h.alertIcon:ClearAllPoints()
            h.alertIcon:SetPoint(right and "RIGHT" or "LEFT", h.icon, right and "LEFT" or "RIGHT", right and -x or x, mid)
        end
        y = y - l.size * scale * GearRow.LEADING - GearRow.BETWEEN
    end
end

-- Beside the item level, after its last letter.
function GearRow.PlaceSockets(h, wide, mid)
    if h.cfg.gems ~= "inline" then return end
    local right = h.side == "right"
    for i = 1, h.socketsShown do
        local s = h.sockets[i]
        local x = h.gap + wide + GearRow.SOCKETS_FROM + (i - 1) * (GearRow.SOCKET + GearRow.SOCKET_GAP)
        s:ClearAllPoints()
        s:SetPoint(right and "RIGHT" or "LEFT", h.icon, right and "LEFT" or "RIGHT", right and -x or x, mid)
    end
end

function GearRow.PaintSockets(h, info, cfg)
    local where = cfg.gems
    local n = (where == "icon" or (where == "inline" and h.names)) and #info.sockets or 0
    h.socketsShown = n
    for i = 1, math.max(n, #h.sockets) do
        local s = h.sockets[i] or makeSocket(h)
        h.sockets[i] = s
        local d = info.sockets[i]
        s:SetShown(i <= n)
        if i <= n then
            local size = where == "icon" and GearRow.ICON_SOCKET or GearRow.SOCKET
            s:SetSize(size, size)
            s.gem:SetShown(not d.empty)
            s.hole:SetShown(d.empty == true)
            local lit = d.empty and info.hole and cfg.warnEmpty
            local c = lit and GearRow.HOLE_LIT or GearRow.HOLE
            s.rim:SetVertexColor(c[1], c[2], c[3])
            s.hole:SetVertexColor(c[1], c[2], c[3], lit and 0.55 or 0.3)
            if not d.empty then s.gem:SetTexture(d.icon) end
            if where == "icon" then
                -- The item level can have the right corner, so the gems keep to the left then.
                local right = h.side == "right" and h.corner:GetText() == ""
                local x = 3 + (i - 1) * (size + GearRow.ICON_SOCKET_GAP)
                s:ClearAllPoints()
                s:SetPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT", h.icon, right and "BOTTOMRIGHT" or "BOTTOMLEFT", right and -x or x, 2)
            end
        end
    end
end

function GearRow.PaintWash(h, kind)
    local M = DUI.Motion
    kind = h.names and kind or nil
    if kind == h.washKind then return end
    h.washKind = kind
    if not kind then
        for _, t in ipairs(h.wash) do M.AlphaTo(t, 0, M.FAST, true) end
        return
    end
    local right, stops = h.side == "right", GearRow.WASH[kind]
    for i, t in ipairs(h.wash) do
        local from, to = GearRow.WASH_AT[i] * h.washW, GearRow.WASH_AT[i + 1] * h.washW
        t:ClearAllPoints()
        t:SetPoint("TOP" .. (right and "RIGHT" or "LEFT"), h.icon, "TOP" .. (right and "LEFT" or "RIGHT"), right and -from or from, 0)
        t:SetPoint("BOTTOM" .. (right and "RIGHT" or "LEFT"), h.icon, "BOTTOM" .. (right and "LEFT" or "RIGHT"), right and -from or from, 0)
        t:SetWidth(to - from)
        local a, b = stops[i], stops[i + 1]
        if right then a, b = b, a end
        Style.Gradient(t, "HORIZONTAL", a[1] / 255, a[2] / 255, a[3] / 255, a[4], b[1] / 255, b[2] / 255, b[3] / 255, b[4])
        M.AlphaTo(t, 1, M.NORMAL)
    end
end

function GearRow.PaintBadge(h, info, cfg)
    local file, c
    if info.venom and cfg.badgeVenom then file, c = "ui-venomforged.png", GearRow.VENOM
    elseif info.crafted and cfg.badgeCrafted then file, c = "ui-crafted.png", GearRow.CRAFTED end
    h.badge:SetShown(file ~= nil)
    if not file then return end
    h.badge.tex:SetTexture(DUI.MEDIA .. file)
    h.badge.tex:SetVertexColor(c[1], c[2], c[3])
    h.badge.edge:SetVertexColor(c[1], c[2], c[3])
end

-- The rest of a slot, after Slots.Paint did the icon and the name. warning: its
-- wear, or that a set leaves it out, which goes before everything else.
function GearRow.Paint(h, e, opts, warning)
    local cfg, info = opts.gear, opts.info[h.key] or { sockets = {} }
    h.cfg = cfg
    local quiet = e.empty == true
    if not quiet and not cfg.names then h.name:SetText("") end
    if not warning then
        local text = quiet and L["Empty"] or GearRow.Detail(e, info, cfg, opts.itemLevel ~= false and opts.levelInIcon ~= true)
        h.line:SetText(text)
        h.lineFull = text
    end
    local enchant = not quiet and ns.GearInfo.EnchantText(e.enchant, cfg.enchant) or nil
    h.enchant:SetText(enchant or "")
    Style.InkText(h.enchant, "GOOD")
    h.mark:SetVertexColor(Style.Accent())
    local kind, words, plus = GearRow.Alert(info, cfg)
    h.alert:SetText(words or "")
    -- With icons only, the sign alone sits in the icon's inner corner.
    h.alertIcon:SetShown(kind ~= nil and (h.names or h.dot:IsShown() ~= true))
    if kind then
        local c = (kind == "socket") and Style.INK.WARN or Style.INK.DAMAGE
        h.alertIcon:SetTexture(DUI.MEDIA .. (plus and "ui-socket-add.png" or "ui-warning.png"))
        h.alertIcon:SetVertexColor(c[1], c[2], c[3])
        if not h.names then
            local p = h.side == "right" and "TOPLEFT" or "TOPRIGHT"
            h.alertIcon:ClearAllPoints()
            h.alertIcon:SetPoint(p, h.icon, p, h.side == "right" and 3 or -3, -3)
        end
    end
    h.alertIcon:SetParent(h.names and h or h.icon)
    h.alertBack:SetShown(h.alertIcon:IsShown() and not h.names)
    h.mark:SetShown(enchant ~= nil and not h.names and not kind and not h.dot:IsShown())
    GearRow.PaintSockets(h, info, cfg)
    GearRow.PaintWash(h, kind)
    GearRow.PaintBadge(h, info, cfg)
    GearRow.Words(h)
    local M = DUI.Motion
    if h.rowPainted and h:IsVisible() and h.names then
        if enchant and enchant ~= h.enchantText then M.Fade(h.enchant, 0, 1, M.SLOW) end
        if words and words ~= h.alertText then M.Fade(h.alert, 0, 1, M.NORMAL) end
    end
    h.rowPainted, h.enchantText, h.alertText = true, enchant, words
end
