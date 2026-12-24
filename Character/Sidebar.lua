-- Retail's right column: the game's three side tabs (stats, titles, equipment
-- sets) as chips, and the item level over the stats, since on retail that number
-- is what a glance is for.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.Sidebar = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style

local Sidebar = {}
ns.Sidebar = Sidebar

Sidebar.PANES = { "stats", "titles", "sets" }
Sidebar.CHIP_GAP = 6
Sidebar.MARGIN = 6                -- above and under the chips
Sidebar.LEVEL_SIZE = 26
Sidebar.LEVEL_TOP, Sidebar.LEVEL_BOTTOM = 8, 2
Sidebar.LEVEL_H = Sidebar.LEVEL_TOP + Sidebar.LEVEL_SIZE + 4 + Style.SIZE.small + 4 + Sidebar.LEVEL_BOTTOM
Sidebar.panes = {}                -- id -> { build(parent) -> frame, refresh(), frame }
Sidebar.chips = {}

local function label(id)
    if id == "stats" then return PAPERDOLL_SIDEBAR_STATS or L["Stats"] end
    if id == "titles" then return PAPERDOLL_SIDEBAR_TITLES or L["Titles"] end
    return PAPERDOLL_SIDEBAR_SETS or L["Sets"]
end

-- A pane beside the stats: build(parent) makes its frame the first time it is
-- shown, refresh() fills it while it is the one in view.
function Sidebar.Register(id, pane) Sidebar.panes[id] = pane end

-- What the item level's hover says, as the game's own row: the overall average,
-- what's equipped when that differs, what the number means, and the PvP level
-- when it is another. Returns the lines it added.
function Sidebar.LevelTip()
    local shown, overall, equipped, pvp = ns.Gear.Levels()
    local Tips, out = DUI.Tips, {}
    if not shown then return out end
    Tips.Clear()
    Tips.Line(L["Overall"], tostring(overall), "pop")
    out[#out + 1] = L["Overall"] .. " " .. overall
    if shown ~= overall then
        Tips.Line(L["Equipped"], tostring(math.floor(equipped)))
        out[#out + 1] = L["Equipped"] .. " " .. math.floor(equipped)
    end
    if type(STAT_AVERAGE_ITEM_LEVEL_TOOLTIP) == "string" then
        Tips.Text(STAT_AVERAGE_ITEM_LEVEL_TOOLTIP)
        out[#out + 1] = STAT_AVERAGE_ITEM_LEVEL_TOOLTIP
    end
    if pvp and pvp ~= overall then
        Tips.Line(L["PvP item level"], tostring(pvp))
        out[#out + 1] = L["PvP item level"] .. " " .. pvp
    end
    return out
end

local function levelEnter(self)
    if type(GameTooltip) ~= "table" then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(STAT_AVERAGE_ITEM_LEVEL or L["Item level"], 1, 1, 1)
    Sidebar.LevelTip()
    DUI.Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function levelLeave()
    if type(GameTooltip) == "table" then GameTooltip:Hide() end
end

local function buildLevel(page)
    local f = CreateFrame("Frame", nil, page)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    DUI.Palette.Paint(f.bg, "SetColorTexture", ns.CharacterPage.INSET)
    f.num = Style.Text(f, Sidebar.LEVEL_SIZE, "CENTER")
    f.num:SetPoint("TOP", f, "TOP", 0, -Sidebar.LEVEL_TOP)
    f.sub = Style.Text(f, Style.SIZE.small, "CENTER")
    f.sub:SetPoint("TOP", f.num, "BOTTOM", 0, -4)
    Style.InkText(f.sub, "LABEL")
    f:EnableMouse(true)
    f:SetScript("OnEnter", levelEnter)
    f:SetScript("OnLeave", levelLeave)
    f.OnSmartNavSelect, f.OnSmartNavDeselect = levelEnter, levelLeave
    DUI.Pad.MakeStop(f)
    return f
end

function Sidebar.Build(page)
    Sidebar.page = page
    local bar = CreateFrame("Frame", nil, page)
    Sidebar.bar = bar
    local last
    for _, id in ipairs(Sidebar.PANES) do
        local chip = DUI.Widgets.Chip(bar, label(id))
        chip.FitWidth()
        if last then chip:SetPoint("LEFT", last, "RIGHT", Sidebar.CHIP_GAP, 0)
        else chip:SetPoint("LEFT", bar, "LEFT", 0, 0) end
        chip:SetScript("OnClick", function() Sidebar.Show(id) end)
        Sidebar.chips[id] = chip
        last = chip
    end
    Sidebar.level = buildLevel(page)
    Sidebar.current = Sidebar.current or "stats"
end

-- The room under the chips, as { x, y, w, h } from the page's top left.
function Sidebar.Body(r)
    local top = Sidebar.MARGIN + DUI.Widgets.CHIP_HEIGHT + Sidebar.MARGIN
    return { x = r.x, y = r.y - top, w = r.w, h = r.h - top }
end

local function put(page, f, r)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", page, "TOPLEFT", r.x, r.y)
    f:SetSize(r.w, r.h)
end

-- r: the whole column's rect (CharacterPage.Rects().stats).
function Sidebar.Place(page, r)
    Sidebar.rect = r
    put(page, Sidebar.bar, { x = r.x, y = r.y - Sidebar.MARGIN, w = r.w, h = DUI.Widgets.CHIP_HEIGHT })
    local body = Sidebar.Body(r)
    put(page, Sidebar.level, { x = body.x, y = body.y, w = body.w, h = Sidebar.LEVEL_H })
    put(page, page.stats, { x = body.x, y = body.y - Sidebar.LEVEL_H, w = body.w, h = body.h - Sidebar.LEVEL_H })
    for _, pane in pairs(Sidebar.panes) do
        if pane.frame then put(page, pane.frame, body) end
    end
end

local function paneFrame(id)
    local pane = Sidebar.panes[id]
    if not pane then return nil end
    if not pane.frame then
        pane.frame = pane.build(Sidebar.page)
        pane.frame.bg = pane.frame:CreateTexture(nil, "BACKGROUND")
        pane.frame.bg:SetAllPoints()
        DUI.Palette.Paint(pane.frame.bg, "SetColorTexture", ns.CharacterPage.INSET)
        if Sidebar.rect then put(Sidebar.page, pane.frame, Sidebar.Body(Sidebar.rect)) end
    end
    return pane.frame
end

function Sidebar.Show(id)
    local page = Sidebar.page
    if not page or (id ~= "stats" and not Sidebar.panes[id]) then return end
    local moved = Sidebar.current ~= id
    Sidebar.current = id
    for _, key in ipairs(Sidebar.PANES) do Sidebar.chips[key].SetOn(key == id) end
    local stats = id == "stats"
    page.stats:SetShown(stats)
    Sidebar.level:SetShown(stats)
    for key, pane in pairs(Sidebar.panes) do
        if key ~= id and pane.frame then pane.frame:Hide() end
    end
    local shown = stats and page.stats or paneFrame(id)
    if not stats then shown:Show() end
    Sidebar.Refresh(page)
    if moved and shown:IsVisible() then
        DUI.Motion.Tween(shown, 0, 1, DUI.Motion.FAST, function(a) shown:SetAlpha(a) end)
    end
end

function Sidebar.PaintLevel()
    local f = Sidebar.level
    local shown, overall = ns.Gear.Levels()
    Style.InkText(f.num, "pop")
    DUI.Motion.CountTo(f.num, shown, function(n) return n and tostring(n) or "--" end)
    local text = STAT_AVERAGE_ITEM_LEVEL or L["Item level"]
    if shown and overall and overall > shown then
        text = text .. "  ·  " .. string.format(L["%d in bags"], overall)
    end
    f.sub:SetText(text)
end

function Sidebar.Refresh(page)
    if not Sidebar.bar then return end
    for _, key in ipairs(Sidebar.PANES) do Sidebar.chips[key].SetOn(key == Sidebar.current) end
    if Sidebar.current == "stats" then
        Sidebar.PaintLevel()
    else
        page.stats:Hide()
        Sidebar.level:Hide()
        local pane = Sidebar.panes[Sidebar.current]
        if pane and pane.frame and pane.refresh then pane.refresh() end
    end
end
