-- The panel beside the inspect window: what their gear gives (ns.Stats), next to how
-- that compares with the player's own gear. A button on the window's header shows or
-- hides it, kept in the module's `stats` setting.

local _, DUI = ...
DUI.Inspect = DUI.Inspect or {}
local ns = DUI.Inspect
local L = DUI.L
local Style = DUI.Style

local Panel = {}
ns.StatsPanel = Panel

Panel.W = 230         -- the panel's width
Panel.EDGE = 14       -- inside padding
Panel.TOP = 44        -- the list starts under the title and column heads
Panel.ROW = 20        -- one stat
Panel.THEM_W, Panel.DIFF_W = 50, 44   -- the two number columns, right-aligned
Panel.ICON = "ui-data-crit.png"

local function fmt(n)
    if type(n) ~= "number" then return "" end   -- Motion.CountTo clearing the text
    if type(BreakUpLargeNumbers) == "function" then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

-- Hit and crit are in percent, like the item tooltips: one decimal ("1.0%").
local function pct(n)
    if type(n) ~= "number" then return "" end
    return string.format("%.1f%%", n)
end
local function fmtOf(key) return ns.Stats.IsPercent(key) and pct or fmt end

local function signed(n, f) return (n > 0 and "+" or "") .. f(n) end

-- One stat: name on the left, their number, then the difference.
local function makeStat(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:EnableMouse(true)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.diff = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.diff:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.diff:SetWidth(Panel.DIFF_W)
    b.them = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.them:SetPoint("RIGHT", b.diff, "LEFT", 0, 0)
    b.them:SetWidth(Panel.THEM_W)
    b.name:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.name:SetPoint("RIGHT", b.them, "LEFT", -4, 0)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function(self) Panel.Tip(self) end)
    b:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return b
end

-- The item lines a stat comes from, theirs, then the player's total.
function Panel.Tip(b)
    local d = b.data
    if not (d and GameTooltip) then return end
    local Tips = DUI.Tips
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    if d.set then
        Tips.Title(d.set.name, DUI.Win.Parts.QualityColor(d.set.quality))
        Tips.Line(L["Pieces worn"], d.set.total and (d.set.worn .. " / " .. d.set.total) or tostring(d.set.worn))
        for _, line in ipairs(Panel.SetLines(d.set)) do Tips.Text(line.text, line.on and Style.INK.GOOD or Style.INK.OFF) end
    else
        Tips.Title(ns.Stats.Label(d.key))
        local f = fmtOf(d.key)
        for _, it in ipairs(d.from or {}) do Tips.Line(it.name or "", f(it.n)) end
        Tips.Gap()
        Tips.Line(L["You"], f(d.mine))
    end
    Tips.Flush()
    GameTooltip:Show()
end

-- A set's bonus lines as the game writes them on a worn piece's tooltip: "(2) Set: ...",
-- lit when they're active. Read from the tooltip data of the first piece worn.
function Panel.SetLines(set)
    local out = {}
    local get = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    local unit = ns.Window.unit
    if not (get and unit and set.slots and set.slots[1]) then return out end
    local data = get(unit, set.slots[1])
    if type(data) ~= "table" or type(data.lines) ~= "table" then return out end
    local on = DUI.GamePattern(ITEM_SET_BONUS)
    local off = DUI.GamePattern(ITEM_SET_BONUS_GRAY)
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if type(text) == "string" and not DUI.IsSecret(text) then
            if on and text:match("^" .. on .. "$") then out[#out + 1] = { text = text, on = true }
            elseif off and text:match("^" .. off .. "$") then out[#out + 1] = { text = text, on = false } end
        end
    end
    return out
end

local function build(p)
    p.title = Style.Text(p, Style.SIZE.head, "LEFT")
    p.title:SetPoint("TOPLEFT", p, "TOPLEFT", Panel.EDGE, -12)
    Style.InkText(p.title, "VALUE")
    p.diffHead = Style.Text(p, Style.SIZE.small, "RIGHT")
    p.diffHead:SetPoint("TOPRIGHT", p, "TOPRIGHT", -Panel.EDGE, -32)
    p.diffHead:SetWidth(Panel.DIFF_W)
    p.themHead = Style.Text(p, Style.SIZE.small, "RIGHT")
    p.themHead:SetPoint("RIGHT", p.diffHead, "LEFT", 0, 0)
    p.themHead:SetWidth(Panel.THEM_W)
    Style.InkText(p.diffHead, "LABEL")
    Style.InkText(p.themHead, "LABEL")
    p.stack = DUI.Win.Parts.Stack(p, { top = Panel.TOP, bottom = Panel.EDGE, side = Panel.EDGE })
    p.stack.wide = Panel.W - 2 * Panel.EDGE
    p.empty = Style.Text(p, Style.SIZE.body, "CENTER")
    p.empty:SetPoint("TOP", p, "TOP", 0, -Panel.TOP - 8)
    p.empty:SetWidth(Panel.W - 2 * Panel.EDGE)
    Style.InkText(p.empty, "LABEL")
end

-- Who was last filled in: a new player counts up from zero, late links from before.
local function counter(fs, n, fresh, M, f)
    if fresh then M.CountTo(fs, nil, f); M.CountTo(fs, 0, f) end
    M.CountTo(fs, n, f)
end

local function fill(p)
    local unit = ns.Window.unit
    if not unit then return end
    p.title:SetText(L["Their gear gives"])
    p.themHead:SetText(L["Them"])
    p.diffHead:SetText(L["vs you"])
    local theirs = ns.Stats.Read(unit)
    local mine = ns.Stats.Read("player")
    local guid = UnitGUID(unit)
    local who = (type(guid) == "string" and not DUI.IsSecret(guid)) and guid or ("unit:" .. unit)
    local fresh = p.who ~= who
    p.who = who
    local s, M, INK, Parts = p.stack, DUI.Motion, Style.INK, DUI.Win.Parts
    local spots = s:Spots()
    s:Begin()
    p.drawn = {}
    -- Every key either side has, sorted into its group.
    local keys = {}
    for k in pairs(theirs.totals) do keys[k] = true end
    for k in pairs(mine.totals) do keys[k] = true end
    for _, g in ipairs(ns.Stats.GROUPS) do
        local list = {}
        if g.id == "other" then
            for k in pairs(keys) do if ns.Stats.GroupOf(k) == "other" then list[#list + 1] = k end end
            table.sort(list, function(a, b) return ns.Stats.Label(a) < ns.Stats.Label(b) end)
        else
            for _, k in ipairs(g.keys) do if keys[k] then list[#list + 1] = k end end
        end
        if #list > 0 then
            s:Section(g.label)
            for _, key in ipairs(list) do
                local them, me = theirs.totals[key] or 0, mine.totals[key] or 0
                local b = s:Piece("stat", makeStat, Panel.ROW, 0, "stat:" .. key)
                b.data = { key = key, from = theirs.from[key], mine = me }
                b.name:SetText(ns.Stats.Label(key))
                Style.InkText(b.name, "LABEL")
                local f = fmtOf(key)
                counter(b.them, them, fresh, M, f)
                Style.InkText(b.them, "pop")
                local d = math.floor((them - me) * 10 + 0.5) / 10   -- percents add up in tenths
                b.diff:SetText(d ~= 0 and signed(d, f) or "")
                Style.InkText(b.diff, d > 0 and "GOOD" or "DAMAGE")
                p.drawn[#p.drawn + 1] = { key = key, group = g.id, piece = b, name = b.name, them = b.them, diff = b.diff }
            end
        end
    end
    if #theirs.sets > 0 then
        s:Section(L["Sets"])
        for _, set in ipairs(theirs.sets) do
            local b = s:Piece("stat", makeStat, Panel.ROW, 0, "set:" .. set.id)
            b.data = { set = set }
            b.name:SetText(set.name)
            b.name:SetTextColor(DUI.Win.Parts.QualityColor(set.quality))
            local pop = Parts.Hex({ Style.Pop() })
            b.them:SetText(set.total and (pop .. set.worn .. "|r" .. Parts.Hex(INK.LABEL) .. " / " .. set.total .. "|r")
                or (pop .. set.worn .. "|r"))
            b.diff:SetText("")
        end
    end
    s:End()
    s:Ease(spots)
    p.empty:SetText(L["No stats yet."])
    p.empty:SetShown(#p.drawn == 0 and #theirs.sets == 0)
end

function Panel.Shown() return ns.Setting("stats") == true end

-- Built with the window (Insp.Build): the panel and its header button.
function Panel.Build(f)
    Panel.side = DUI.Win.Side(f, { w = Panel.W, build = build, fill = fill })
    local side = Panel.side
    side.button = DUI.Win.HeaderIcon(f, Panel.ICON, function()
        return Panel.Shown() and L["Hide their stats"] or L["Their stats"]
    end, function()
        DUI:Set("Inspect", "stats", not Panel.Shown())
        Panel.Apply(true)
    end)
    Panel.Apply(false)
end

-- The setting changed (header button, options, profile switch).
function Panel.Apply(animate)
    local side = Panel.side
    if not side then return end
    local on = Panel.Shown()
    side.button.lit = on
    side.button.Paint(false)
    if side.Shown() ~= on then side.Show(on, animate) end
end

-- New answers for the unit shown (Insp.Refill).
function Panel.Fill()
    if Panel.side then Panel.side.Fill() end
end
