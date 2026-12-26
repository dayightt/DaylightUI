-- What the Raider.IO addon knows about someone, on the cards and tooltips of retail's group
-- finder: the main's rating, the best key in every dungeon of the season, and the raid.
-- Only for players who run that addon. It is asked for one person at a time, the one
-- picked or under the mouse, and nothing of its data is kept.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = ns.Retail
local Data = Retail.Data
local plain = ns.Data.Plain

local Rio = {}
Retail.RaiderIO = Rio

-- What a card shows of it: "keys", "raid", or nil where neither says anything.
local function kindOf(info)
    if not info or info.isPvpActivity then return nil end
    if info.categoryID == Data.RAIDS then return "raid" end
    if info.categoryID == Data.DUNGEONS or info.categoryID == Data.CUSTOM then return "keys" end
end

local function holds(list, id)
    for _, v in ipairs(type(list) == "table" and list or {}) do if v == id then return true end end
    return false
end

-- A run from the game itself is newer than Raider.IO's, which comes with an addon update.
local function better(k, runs)
    for i = 1, 2 do
        local r = runs[i]
        local name, level = type(r) == "table" and plain(r.mapName), type(r) == "table" and plain(r.bestRunLevel) or 0
        if name and (name == k.name or name == k.said) then
            local late = plain(r.finishedSuccess) ~= true
            if level > k.level or level == k.level and k.late and not late then k.level, k.late = level, late end
        end
    end
end

local function readKeys(m, act, info, runs)
    local out, any = {}, false
    for _, s in ipairs(m.sortedDungeons or {}) do
        local d = s.dungeon
        local name, _, _, icon = C_ChallengeMode.GetMapUIInfo(d.keystone_instance)
        local k = { name = name or d.name, said = d.name, short = d.shortName, icon = icon, level = s.level or 0, late = (s.chests or 0) == 0, index = d.index or 0,
            here = holds(d.lfd_activity_ids, act) or (info.mapID or 0) > 0 and info.mapID == d.instance_map_id }
        better(k, runs)
        any = any or k.level > 0
        out[#out + 1] = k
    end
    -- This group's dungeon first, the others always in the same spot, so two people compare at a glance.
    table.sort(out, function(a, b)
        if a.here ~= b.here then return a.here end
        return a.index < b.index
    end)
    return any and out or nil
end

local function difficulty(n)
    if n == 3 then return PLAYER_DIFFICULTY6 or L["Mythic"] end
    if n == 2 then return PLAYER_DIFFICULTY2 or L["Heroic"] end
    return PLAYER_DIFFICULTY1 or L["Normal"]
end

-- The raid the lines are about: the group's own, or the season's big one.
local function raidOf(r, info, kind)
    local best
    for _, list in ipairs({ r.progress or {}, r.mainProgress or {} }) do
        for _, p in ipairs(list) do
            if kind == "raid" then
                if p.raid.mapId == info.mapID then return p.raid end
            elseif not best or p.raid.bossCount > best.bossCount then best = p.raid end
        end
    end
    return best
end

-- Hardest first, without an easier one that says nothing more.
local function steps(list, raid)
    local mine, out = {}, {}
    for _, p in ipairs(list or {}) do if p.raid == raid and p.progressCount > 0 then mine[#mine + 1] = p end end
    table.sort(mine, function(a, b)
        if a.difficulty ~= b.difficulty then return a.difficulty > b.difficulty end
        return a.progressCount > b.progressCount
    end)
    for _, p in ipairs(mine) do
        local last = out[#out]
        if not last or p.difficulty < last.difficulty and p.progressCount > last.progressCount then out[#out + 1] = p end
    end
    return out
end

local function readRaid(r, info, kind)
    local raid = raidOf(r, info, kind)
    if not raid then return nil end
    local out = {}
    local function add(p, label) out[#out + 1] = { label = label, n = p.progressCount, of = raid.bossCount, kills = p.killsPerBoss, raid = raid.name } end
    local own, main = steps(r.progress, raid), steps(r.mainProgress, raid)[1]
    for i = math.min(2, #own), 1, -1 do add(own[i], difficulty(own[i].difficulty)) end
    local top = own[1]
    if main and (not top or main.difficulty > top.difficulty or main.difficulty == top.difficulty and main.progressCount > top.progressCount) then
        add(main, string.format(L["Main, %s"], difficulty(main.difficulty)))
    end
    return #out > 0 and out or nil
end

local function read(name, act, info, kind, score, runs)
    local p = RaiderIO.GetProfile(name)
    if type(p) ~= "table" then return nil end
    local d = { kind = kind }
    local m = p.mythicKeystoneProfile
    -- blocked: Raider.IO's own word for data too old to show.
    if m and not m.blocked and kind == "keys" then
        local main = m.mplusMainCurrent and m.mplusMainCurrent.score or 0
        if main > math.max(score or 0, m.currentScore or 0) then d.main = main end
        d.keys = readKeys(m, act, info, runs)
    end
    if p.raidProfile then d.raid = readRaid(p.raidProfile, info, kind) end
    return (d.main or d.keys or d.raid) and d or nil
end

-- What it knows of someone, or nil. score and runs are what the game itself says of them:
-- the rating, and up to two runs.
function Rio.Read(name, act, info, score, runs)
    local kind = kindOf(info)
    if Rio.off or not kind or type(_G.RaiderIO) ~= "table" then return nil end
    if DUI.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    -- Always with the realm: a bare "Target" would be read as your target.
    if not name:find("-", 1, true) then
        local realm = GetNormalizedRealmName()
        if not realm then return nil end
        name = name .. "-" .. realm
    end
    local ok, d = DUI.SafeReturn(read, name, act, info, kind, score, runs or {})
    -- Reported once: every look at a card would report it again.
    if not ok then Rio.off = true return nil end
    return d
end

-- On a card ---------------------------------------------------------------------------------

local TILE_H, GAP_X, GAP_Y, COLS, PIP_H, PIP_GAP = 42, 6, 7, 4, 6, 3

local function state(k) return k.level == 0 and "none" or k.late and "late" or "done" end
local function said(k)
    if k.level == 0 then return L["Not done this season"] end
    return string.format(k.late and L["%s over time"] or L["%s in time"], "+" .. k.level)
end

local function fill(parent, layer, sub, out)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(Parts.WHITE)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", -out, out)
    t:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", out, -out)
    return t
end

local function makeTile(b)
    local t = CreateFrame("Frame", nil, b)
    t:EnableMouse(true)
    t.ring = fill(t, "BACKGROUND", -8, 1)
    DUI.Palette.Paint(t.ring, "SetVertexColor", W.BUTTON.bandMain, 1)
    t.here = fill(t, "BACKGROUND", -7, 1)
    t.edge = fill(t, "BACKGROUND", -6, 0)
    DUI.Palette.Paint(t.edge, "SetVertexColor", Style.BORDER, 1)
    t.icon = fill(t, "BORDER", 0, -1)
    t.shade = fill(t, "ARTWORK", 0, -1)
    Style.Gradient(t.shade, "VERTICAL", 0, 0, 0, 0.75, 0, 0, 0, 0.1)
    t.hi = fill(t, "ARTWORK", 1, -1)
    DUI.Palette.Paint(t.hi, "SetVertexColor", Parts.HI, Parts.HI[4] or 1)
    t.hi:Hide()
    t.level = Style.Text(t, Style.SIZE.body, "CENTER")
    t.level:SetPoint("BOTTOM", t, "BOTTOM", 0, 3)
    t:SetScript("OnEnter", function(self)
        Parts.Light(self.hi, true)
        W.Tooltip(self, self.name, self.said)
    end)
    t:SetScript("OnLeave", function(self) Parts.Light(self.hi, false); W.HideTooltip() end)
    return t
end

local function makeTiles(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.tiles = {}
    return b
end

local function drawKeys(body, keys)
    local rows = math.ceil(#keys / COLS)
    local b = body:Piece("riokeys", makeTiles, rows * TILE_H + (rows - 1) * GAP_Y + 4, 7, "riokeys")
    -- A pixel in from the sides: the list cuts off what reaches past it.
    local w = (body:Width() - 4 - (COLS - 1) * GAP_X) / COLS
    for i = 1, math.max(#keys, #b.tiles) do
        local k, t = keys[i], b.tiles[i]
        if k then
            if not t then t = makeTile(b); b.tiles[i] = t end
            t:SetSize(w, TILE_H)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", b, "TOPLEFT", 1 + ((i - 1) % COLS) * (w + GAP_X), -2 - math.floor((i - 1) / COLS) * (TILE_H + GAP_Y))
            t.name, t.said, t.state = k.name, said(k), state(k)
            t.icon:SetTexture(k.icon or Data.FindIcon(Data.DUNGEONS))
            t.icon:SetTexCoord(0.08, 0.92, 0.19, 0.81)
            t.icon:SetDesaturated(t.state == "none")
            t.icon:SetAlpha(t.state == "none" and 0.4 or 1)
            t.here:SetShown(k.here)
            if k.here then Style.PaintAccent(t.here, 1) end
            t.level:SetText(k.level > 0 and "+" .. k.level or "")
            Style.InkText(t.level, k.late and "OFF" or "VALUE")
        end
        if t then t:SetShown(k ~= nil) end
    end
end

local function makePips(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:EnableMouse(true)
    b.pips = {}
    b.value = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.value:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -2)
    Style.InkText(b.value, "VALUE")
    b.label = Style.Text(b, Style.SIZE.body, "LEFT")
    b.label:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -2)
    b.label:SetPoint("RIGHT", b.value, "LEFT", -8, 0)
    b.label:SetWordWrap(false)
    Style.InkText(b.label, "TEXT")
    b:SetScript("OnEnter", function(self) W.Tooltip(self, self.raid, self.said) end)
    b:SetScript("OnLeave", function() W.HideTooltip() end)
    return b
end

local function makePip(b)
    local p = CreateFrame("Frame", nil, b)
    p:SetHeight(PIP_H)
    p.edge = fill(p, "BACKGROUND", 0, 0)
    DUI.Palette.Paint(p.edge, "SetVertexColor", W.BUTTON.bandMain, 1)
    p.well = fill(p, "BACKGROUND", 1, -1)
    DUI.Palette.Paint(p.well, "SetVertexColor", Style.BORDER, 1)
    p.lit = fill(p, "ARTWORK", 0, 0)
    return p
end

local function drawPips(body, r, first)
    local b = body:Piece("riopips", makePips, 30, first and 6 or 2, r.label)
    b.label:SetText(r.label)
    b.value:SetText(r.n .. " / " .. r.of)
    b.raid, b.said = r.raid, r.label .. "  " .. r.n .. " / " .. r.of
    local w = (body:Width() - 2 - (r.of - 1) * PIP_GAP) / r.of
    for i = 1, math.max(r.of, #b.pips) do
        local p = b.pips[i]
        if i <= r.of and not p then p = makePip(b); b.pips[i] = p end
        if i <= r.of then
            p:SetWidth(w)
            p:ClearAllPoints()
            p:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", (i - 1) * (w + PIP_GAP), 2)
            -- Which bosses are down where it says so, else only how many.
            local down
            if r.kills then down = (r.kills[i] or 0) > 0 else down = i <= r.n end
            p.lit:SetShown(down)
            if down then Style.PaintAccent(p.lit, 1) end
        end
        p:SetShown(i <= r.of)
    end
end

local function rating(d)
    local c = C_ChallengeMode.GetDungeonScoreRarityColor(d.main)
    return type(c) == "table" and c.r and Retail.Find.Hex(c.r, c.g, c.b) .. d.main .. "|r" or tostring(d.main)
end

-- brief: a key group's leader, whose card has the members to show too: no raid.
function Rio.Card(card, d, brief)
    local body = card.body
    local raid = not (brief and d.kind == "keys") and d.raid
    if not (d.main or d.keys or raid) then return end
    body:Section(L["Raider.IO"])
    if d.main then card.Line(L["Main's rating"], rating(d)) end
    if d.keys then drawKeys(body, d.keys) end
    for i, r in ipairs(raid or {}) do drawPips(body, r, i == 1) end
end

-- In a tooltip: the same in words, the dungeons by their short names.
function Rio.Tip(d)
    Tips.Gap()
    Tips.Text(L["Raider.IO"], Style.INK.LABEL)
    if d.main then Tips.Line(L["Main's rating"], rating(d)) end
    if d.keys then
        local out = {}
        for _, k in ipairs(d.keys) do
            if k.level > 0 then out[#out + 1] = (k.short or k.name) .. " " .. Parts.Hex(k.late and Style.INK.OFF or Style.INK.VALUE) .. "+" .. k.level .. "|r" end
        end
        Tips.Text(table.concat(out, "   "), Style.INK.TEXT)
    end
    for _, r in ipairs(d.raid or {}) do Tips.Line(r.label, r.n .. " / " .. r.of) end
end
