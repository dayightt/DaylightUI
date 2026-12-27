-- Retail's right column: the game's three side tabs (stats, titles, equipment
-- sets) across its top, and the item level big over the stats, since on retail
-- that number is what a glance is for.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.Sidebar = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style

local Sidebar = {}
ns.Sidebar = Sidebar

Sidebar.PANES = { "stats", "titles", "sets" }
Sidebar.TAB_H, Sidebar.TAB_GAP, Sidebar.TAB_WASH = 38, 3, 0.05
Sidebar.TAB_SLANT = 12.35         -- 18 degrees over a tab's height
Sidebar.TAB_OUT = 10              -- the first and last tab run this far past the column, so all three share it evenly
Sidebar.LEVEL_H, Sidebar.LEVEL_SIZE = 104, 62
Sidebar.GLOW_X, Sidebar.GLOW_Y, Sidebar.GLOW_W, Sidebar.GLOW_H = 74, -62, 484, 116
Sidebar.GLOW_ALPHA = 0.33
Sidebar.panes = {}                -- id -> { build(parent) -> frame, refresh(), frame }
Sidebar.tabs = {}

local function label(id)
    if id == "stats" then return L["Stats"] end   -- the game's "Character Stats" is too long for the tab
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
    f:SetClipsChildren(true)   -- the glow is wider than the column
    f.glow = f:CreateTexture(nil, "BORDER")
    f.glow:SetTexture(DUI.MEDIA .. "glow.png")
    f.glow:SetBlendMode("ADD")
    f.glow:SetSize(Sidebar.GLOW_W, Sidebar.GLOW_H)
    f.glow:SetPoint("CENTER", f, "TOPLEFT", Sidebar.GLOW_X, Sidebar.GLOW_Y)
    f.num = Style.Text(f, Sidebar.LEVEL_SIZE, "LEFT")
    f.num:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    f.sub = Style.Text(f, Style.SIZE.head, "LEFT")
    f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -78)
    f.sub:SetWordWrap(false)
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
    for i, id in ipairs(Sidebar.PANES) do
        local tab = DUI.Widgets.SlantTab(bar, label(id), { height = Sidebar.TAB_H, slant = Sidebar.TAB_SLANT, wash = Sidebar.TAB_WASH,
            side = i == 1 and "right" or i == #Sidebar.PANES and "left" or nil })
        tab.text:SetWordWrap(false)
        tab:SetScript("OnClick", function() Sidebar.Show(id, true) end)
        Sidebar.tabs[id] = tab
    end
    Sidebar.level = buildLevel(page)
    page.stats = ns.StatColumn.Build(page, Sidebar.level)
    Sidebar.current = Sidebar.current or "stats"
end

-- The three tabs share the column's width: slanted between each other, straight at
-- the column's own edges.
local function layTabs(w)
    local n, lean = #Sidebar.PANES, Sidebar.TAB_SLANT / 2
    local each = (w + 2 * Sidebar.TAB_OUT - (n - 1) * Sidebar.TAB_GAP) / n
    for i, id in ipairs(Sidebar.PANES) do
        local tab, x = Sidebar.tabs[id], (i - 1) * (each + Sidebar.TAB_GAP) - Sidebar.TAB_OUT
        local left, right = math.max(0, x - lean), math.min(w, x + each + lean)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", Sidebar.bar, "TOPLEFT", left, 0)
        tab:SetWidth(right - left)
        tab.text:SetWidth(right - left - 2 * Sidebar.TAB_SLANT)
    end
end

-- The room under the tabs, as { x, y, w, h } from the page's top left.
function Sidebar.Body(r)
    local top = Sidebar.TAB_H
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
    put(page, Sidebar.bar, { x = r.x, y = r.y, w = r.w, h = Sidebar.TAB_H })
    layTabs(r.w)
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

-- The durability is one of the stats' tiles, so the footer only says it beside another tab.
local function footer(page, instant)
    if page.foot then DUI.Widgets.EaseShown(page.foot.dura, Sidebar.current ~= "stats", instant) end
end

function Sidebar.Show(id, animate)
    local page = Sidebar.page
    if not page or (id ~= "stats" and not Sidebar.panes[id]) then return end
    local moved = Sidebar.current ~= id
    Sidebar.current = id
    for _, key in ipairs(Sidebar.PANES) do Sidebar.tabs[key].Pick(key == id, animate) end
    footer(page)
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
    Style.PaintAccentText(f.num, tostring(f.shown or shown or "--"))   -- the number it counts up from
    f.shown = shown
    local r, g, b = Style.AccentAt(0)
    f.glow:SetVertexColor(r, g, b, Sidebar.GLOW_ALPHA)
    DUI.Motion.CountTo(f.num, shown, function(n) return (Style.AccentText(n and tostring(n) or "--")) end)
    local text = STAT_AVERAGE_ITEM_LEVEL or L["Item level"]
    if shown and overall and overall > shown then
        text = text .. "  ·  " .. string.format(L["%d in bags"], overall)
    end
    f.sub:SetText(text)
end

function Sidebar.Refresh(page)
    if not Sidebar.bar then return end
    -- Only a change: a refresh in the middle of a pick would cut its fade short.
    for _, key in ipairs(Sidebar.PANES) do
        local tab, on = Sidebar.tabs[key], key == Sidebar.current
        if (tab.picked == true) ~= on then tab.Pick(on) end
    end
    footer(page, not page:IsVisible())
    if Sidebar.current == "stats" then
        Sidebar.PaintLevel()
    else
        page.stats:Hide()
        Sidebar.level:Hide()
        local pane = Sidebar.panes[Sidebar.current]
        if pane and pane.frame and pane.refresh then pane.refresh() end
    end
end
