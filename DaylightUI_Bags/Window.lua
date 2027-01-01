-- Bag windows: a draggable title bar with the close X, a tool row (search plus
-- the window's buttons), the grid and a footer. The bag is one window; the bank
-- (Bank.lua) is built the same way with its own slot set, settings, search and
-- tools. Also the module's wiring: building, settings, and keeping each window
-- filled and laid out as the bags change.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style, Pixel = DUI.Style, DUI.Pixel

local Window = {}
ns.Window = Window

Window.NAME = "DaylightUIBag"
Window.EDGE = 10             -- inner margin
Window.TITLE = DUI.Win.HEADER   -- header height: portrait, title and sub line
Window.ROW = 22              -- tool row height (search and buttons)
Window.GAP = 6               -- between rows
Window.TOOL_GAP = 4          -- between the tool row's buttons
Window.SEARCH_GAP = 6        -- between the search box (or the filters in its place) and the buttons
Window.FOOTER_ROW = 18       -- the footer's text and button row
Window.BAR_GAP = 2           -- between that row and the row above it
Window.SELL_ROW = 18         -- the row holding the free-slots bar and Sell junk
Window.BAR_W = 64            -- the free-slots bar's width
Window.FOOTER = Window.FOOTER_ROW + Window.BAR_GAP + Window.SELL_ROW
-- Filters under the search, words like the header tabs (still called chips in
-- the code). One shows only the groups listed (keys of Cat.PRIORITY). They show
-- while the search is in use or a filter is picked (Window.FiltersWanted).
Window.CHIPS = {
    { id = "all" },
    { id = "gear", groups = { "sets", "weapon", "armor" } },
    { id = "use", groups = { "hearthstone", "consumable" } },
    { id = "trade", groups = { "reagent", "tradegoods", "recipe" } },
    { id = "quest", groups = { "quest" } },
    { id = "junk", groups = { "junk" } },
}
local CHIP_LABEL = {
    all = function() return ALL or L["All"] end,
    gear = function() return L["Gear"] end,
    use = function() return L["Use@@usable items"] end,
    trade = function() return L["Trade@@crafting goods"] end,
    quest = function() return QUESTS_LABEL or L["Quest@@quest items"] end,
    junk = function() return L["Junk"] end,
}
Window.TEXT_SIZE = Style.SIZE.body
Window.DIM = DUI.Style.INK.LABEL   -- hints, small icons, count labels
-- Free slot thresholds for warn and bad colors, same as the InfoPanel bag
-- data text (DT.BAGS_WARN/BAGS_BAD).
Window.FREE_WARN, Window.FREE_BAD = 4, 0
Window.DEFAULT_POINT = { "BOTTOMRIGHT", "BOTTOMRIGHT", -24, 220 }
-- Tool row icons (Media files, W.IconButton); the portrait keeps the game's bag.
Window.SORT_ICON = "ui-sort.png"
Window.SLOTS_ICON = "ui-section-bags.png"
Window.VIEW_ICON = "ui-view.png"
Window.STACK_ICON = "ui-stack.png"
Window.BANK_ICON = "ui-bank.png"
Window.BAGS_ICON = "Interface\\Icons\\INV_Misc_Bag_08"

ns.windows = {}              -- every window created, bag first

-- Bag settings (the module's own table).
function ns.Setting(key) return ns.module and ns.module.db and ns.module.db[key] end

local function text(parent, size, justify)
    return Style.Text(parent, size, justify)
end

-- Hide first, which clears what the tooltip showed last.
local function tip(owner, title, line, hint)
    owner:SetScript("OnEnter", function(self)
        if self.hover then self.hover(true) end
        GameTooltip:Hide()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local Tips = DUI.Tips
        Tips.Clear()
        -- A piece given as a function may have nothing to say right now (nil), so
        -- "f() or f" would hand the function itself on.
        local function read(v) if type(v) == "function" then return v() end return v end
        Tips.Title(read(title))
        local l = read(line)
        if l then Tips.Text(l) end
        local h = read(hint)
        if h then Tips.Hint(h) end
        Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function(self)
        if self.hover then self.hover(false) end
        GameTooltip:Hide()
    end)
end
Window.Tip = tip

-- A flat tool icon, as tall as the search. tip() takes over its tooltip (with
-- a line saying what it does) and keeps the hover color going through b.hover.
local function iconButton(parent, file)
    local b = DUI.Widgets.IconButton(parent, file, nil, nil, Window.ROW)
    b.hover = b.Paint
    return b
end

-- Small text button (footer buy and gold buttons), built on W.Button.
-- template: a game template to build from (the bank's Buy tab).
function Window.TextButton(parent, label, template)
    local b = CreateFrame("Button", nil, parent, template)
    b:SetHeight(Window.FOOTER_ROW)
    DUI.Widgets.DressButton(b)
    b.text:SetFont(b.text:GetFont(), Window.TEXT_SIZE, "")
    function b.SetLabel(s)
        b.text:SetText(s)
        local w = b.text.GetStringWidth and b.text:GetStringWidth()
        b:SetWidth((type(w) == "number" and w or 40) + 20)
    end
    b.SetLabel(label)
    b.hover = b.Hover
    return b
end

-- The view the view button goes to next: Shelf, Grid, List, round again.
Window.VIEWS = { "categories", "grid", "list" }
function Window.NextView(view)
    for i, v in ipairs(Window.VIEWS) do
        if v == view then return Window.VIEWS[i % #Window.VIEWS + 1] end
    end
    return Window.VIEWS[1]
end

local function searchBox(f)
    -- Each window has its own search.
    local eb = DUI.Widgets.Input(f, { height = Window.ROW, size = Window.TEXT_SIZE, search = true,
        hint = L["Search, or try quest, food, rare"],
        onChange = function(t)
            -- Mid-cleanup the icons still show what they held: end the hold
            -- before matching, or the search dims them by the wrong items.
            Window.SortTouched(f)
            f.match = ns.Search.Parse(t, true)
            Window.MatchAll(f)
            Window.SyncFilters(f)
            ns.Move.Queue()
        end })
    -- The filters come with the search: shown while it has focus.
    eb:HookScript("OnEditFocusGained", function()
        Window.SortTouched(f)
        Window.SyncFilters(f)
    end)
    eb:HookScript("OnEditFocusLost", function()
        -- A click on a filter takes the focus first; that click decides instead.
        if not Window.OverFilters(f) then Window.SyncFilters(f) end
    end)
    -- Hovering the box shows the search syntax.
    eb:HookScript("OnEnter", function(self)
        GameTooltip:Hide()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        ns.Search.Tip(GameTooltip)
        GameTooltip:Show()
    end)
    eb:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return eb
end

-- Position

function Window.Place(f)
    if InCombatLockdown and InCombatLockdown() then return end
    f:SetScale(DUI.Win.Scale(f.Setting("scale")))
    f:ClearAllPoints()
    local pos = f.Setting("position")
    local s, u = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(pos) == "table" and type(pos[1]) == "number" and type(s) == "number" and s > 0 then
        f:SetPoint(type(pos.at) == "string" and pos.at or "TOPLEFT", UIParent, "BOTTOMLEFT", pos[1] * u / s, pos[2] * u / s)
    else
        -- Counted from the play area's edges (General > Size), like every default spot.
        local d = f.defaultPoint
        f:SetPoint(d[1], UIParent, d[2], DUI.Movers.AreaX(d[2], d[3]), d[4])
    end
end

-- The saved spot is relative to the anchor picked in unlock mode's editor
-- (TOPLEFT until one is picked), so the window grows away from it.
local function anchorOf(f) return DUI.Movers.Corner("bags." .. f.kind) or "TOPLEFT" end

local function save(f)
    local left, top, right, bottom = f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom()
    if type(left) ~= "number" or type(top) ~= "number" or type(right) ~= "number" or type(bottom) ~= "number" then return end
    local s, u = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local at = anchorOf(f)
    local x, y = DUI.Movers.PointOf(at, (left + right) / 2, (top + bottom) / 2, right - left, top - bottom)
    f.Set("position", { x * s / u, y * s / u, at = at })
end

-- Unlock mode gets a proxy handle since the window is hidden most of the time.
-- Dragging it sets the window's top-left like a title bar drag would, and the
-- movers' own copy is dropped so the window's setting is the only one.
Window.MOVER_MIN = { 200, 150 }

local function onHandleMoved(f, key)
    local positions = DUI.DB.Positions()
    local p = positions[key]
    if p then
        -- The window's own size, as drawn: the handle can be taller (its least
        -- size), and since it sits on the window's middle, taking its top would
        -- lift the window a few pixels on every move.
        local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local w, hgt = (f:GetWidth() or 0) * r, (f:GetHeight() or 0) * r
        local at = anchorOf(f)
        local x, y = DUI.Movers.PointOf(at, UIParent:GetWidth() / 2 + p[1], UIParent:GetHeight() / 2 + p[2], w, hgt)
        f.Set("position", { x, y, at = at })
        positions[key] = nil
    else
        f.Set("position", nil)    -- reset to the default spot
    end
    DUI.AfterCombat(function()
        Window.Place(f)
        local e, h = DUI.Movers.Get(key), DUI.Movers.Handle(key)
        if DUI.Movers.unlocked and e and h then DUI.Movers.PlaceHandle(e, h) end
    end, "bags:mover:" .. key)
end

-- A window

-- spec: kind ("bag", "bank"), name (global), title, set (a slot set), prefix
-- (settings path in the module, "" or "bank."), defaultPoint, tools (right to
-- left: { icon, title, desc, onClick, onRightClick?, hint? }), onTitleRightClick,
-- onClose, footer(f) to add footer pieces, updateFooter(f), still (shows a saved
-- copy, Viewer.lua, so bag changes never touch it).
function Window.Create(spec)
    local f = CreateFrame("Frame", spec.name, UIParent)
    f.kind, f.set, f.prefix, f.spec = spec.kind, spec.set, spec.prefix or "", spec
    f.defaultPoint = spec.defaultPoint or Window.DEFAULT_POINT
    -- What still needs filling while closed (see Window.MarkDirty).
    f.dirty, f.dirtyAll, f.cdDirty = {}, true, false
    -- Settings: the module's own table, or the one under its prefix. While the bank
    -- has no look of its own, it reads and writes the bags' values for the shared
    -- keys (ns.BANK_SHARED, bank.ownLook).
    local function own()
        local db = ns.module and ns.module.db or {}
        if f.prefix == "" then return db end
        local key = string.match(f.prefix, "^(.-)%.$")
        if type(db[key]) ~= "table" then db[key] = {} end
        return db[key]
    end
    local function shared(key)
        return f.prefix ~= "" and ns.BANK_SHARED[key] and own().ownLook ~= true
    end
    function f.Setting(key)
        if shared(key) then return ns.Setting(key) end
        return own()[key]
    end
    function f.Set(key, value) DUI:Set("Bags", (shared(key) and "" or f.prefix) .. key, value) end
    local view = f.prefix == "" and nil or setmetatable({}, { __index = function(_, k) return f.Setting(k) end })
    function f.Cfg() return view or own() end
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:Hide()
    Style.Shell(f, { window = "Bags" })
    local E = Window.EDGE

    -- The window kit's header: portrait, title, sub line, X, accent line.
    DUI.Win.Header(f, { portrait = true, onClose = spec.onClose })
    DUI.Win.WheelScale(f, function() return f.Setting("scale") end, function(v) f.Set("scale", v) end, 0.5, 1.5)
    f.title:SetText(L[spec.title])
    Window.SetPortrait(f, spec.portrait)

    -- Dragged by the title bar (not over the X).
    local handle = CreateFrame("Frame", nil, f)
    handle:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    handle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Window.TITLE, 0)
    handle:SetHeight(Window.TITLE)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if InCombatLockdown and InCombatLockdown() then return end
        f:SetMovable(true)
        f:StartMoving()
    end)
    handle:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        save(f)
        Window.Place(f)
    end)
    -- Right-click on the title bar (for the bag: toggle the bank, like Bagnon).
    if spec.onTitleRightClick then
        handle:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" then spec.onTitleRightClick(f) end
        end)
    end
    f.handle = handle
    if spec.portraitMenu then Window.PortraitMenu(f, spec.portraitMenu) end

    local moverKey = "bags." .. f.kind
    if not DUI.Movers.Get(moverKey) then
        DUI.Movers.Register(f, moverKey, spec.title, nil, { proxy = true, corner = "TOPLEFT",
            minW = Window.MOVER_MIN[1], minH = Window.MOVER_MIN[2],
            onCorner = function() save(f); Window.Place(f) end,
            onMoved = function(key) onHandleMoved(f, key) end })
    end

    -- Tool row: the window's buttons right to left, the search fills the rest.
    -- A shared icon row ("bags", "bank", "viewer"), so other addons can hide,
    -- move or redress a tool through the API. Each tool's name there is its
    -- key without "Button". A tool with wanted(f) false is left out.
    Window.HeaderShown(f)
    local top = -(Window.Top(f) + Window.GAP)
    f.toolRow = DUI.Widgets.IconRow(f, { name = spec.kind == "bag" and "bags" or spec.kind, size = Window.ROW, gap = 4,
        onChange = function() if f.search and not f.layingTools then Window.ToolsChanged(f) end end })
    f.tools = {}
    for _, t in ipairs(spec.tools or {}) do
        local id = t.key and (string.gsub(t.key, "Button$", "")) or tostring(#f.tools + 1)
        local b = f.toolRow.Add(id, { icon = t.icon, keep = t.keep,
            wanted = t.wanted and function() return t.wanted(f) end or nil }, true)
        b.hover = b.Paint
        if t.onRightClick then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetScript("OnClick", function(_, button)
            if button == "RightButton" and t.onRightClick then t.onRightClick(f) else t.onClick(f) end
        end)
        tip(b, function() return f.toolRow.Say(id, "tip", t.title) end,
            function() return f.toolRow.Say(id, "desc", t.desc) end, t.hint)
        if t.key then f[t.key] = b end
        f.tools[#f.tools + 1] = b
    end
    f.search = searchBox(f)
    f.search:SetPoint("TOPLEFT", f, "TOPLEFT", E, top)
    Window.LayoutTools(f)

    Window.Chips(f)
    f.items = CreateFrame("Frame", nil, f)
    f.items.dluiWindow = f
    f.items:SetPoint("TOPLEFT", f, "TOPLEFT", E, top - Window.ROW - Window.GAP)
    Window.ApplyHeader(f)

    f.free = text(f, Window.TEXT_SIZE, "LEFT")
    f.free:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", E, E)
    DUI.Style.InkText(f.free, "VALUE")
    -- A thin bar of used slots above the free count.
    f.freeBar = DUI.Widgets.Bar(f, DUI.Widgets.BAR_H)
    f.freeBar:SetWidth(Window.BAR_W)
    f.freeBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", E,
        E + Window.FOOTER_ROW + Window.BAR_GAP + (Window.SELL_ROW - DUI.Widgets.BAR_H) / 2)
    f.money = text(f, Window.TEXT_SIZE, "RIGHT")
    f.money:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -E, E)
    if spec.kind == "bag" then
        -- A click on the gold picks some up for a trade or a letter, as the
        -- game's backpack money does.
        f.moneyButton = CreateFrame("Button", nil, f)
        f.moneyButton:SetAllPoints(f.money)
        f.moneyButton:SetScript("OnClick", function() Window.PickUpMoney(f) end)
        -- Shown only at a vendor with something to sell (Window.UpdateSell).
        f.sellJunk = Window.TextButton(f, L["Sell junk"])
        -- On the bar's row, away from the money and currencies below.
        f.sellJunk:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -E, E + Window.FOOTER_ROW + Window.BAR_GAP)
        f.sellJunk:SetScript("OnClick", function() ns.Junk.SellNow() end)
        f.sellJunk:Hide()
        -- A warlock over their Soul Shard limit (Window.UpdateShards). The first
        -- shard goes only on a second click; after that each click deletes the next
        -- one at once while the bag stays open, since the game deletes one a click.
        f.dropShards = Window.TextButton(f, "")
        f.dropShards.fit = 1
        DUI.Widgets.Confirm(f.dropShards, function() return Window.ShardLabel(f.shardsExtra or 0) end, function()
            f.shardsSure = true
            Window.DeleteShard(f)
            return true   -- DeleteShard plays the sound
        end)
        local confirm = f.dropShards:GetScript("OnClick")
        f.dropShards:SetScript("OnClick", function(...)
            if f.shardsSure then return Window.DeleteShard(f) end
            return confirm(...)
        end)
        f.dropShards:HookScript("OnHide", function() Window.EndShards(f) end)
        f.dropShards:Hide()
    end
    -- The viewer only shows saved bags, where nothing can be moved.
    if spec.kind ~= "viewer" then ns.Move.Build(f) end
    if spec.footer then spec.footer(f) end
    Window.Grip(f)

    f:SetScript("OnHide", function(self)
        -- Closed mid-cleanup: the rest fills while closed, and the next open lays it
        -- out at once.
        if self.sorting then
            if self.sorting.changed then self.stale = true end
            self.sorting = nil
        end
        -- A search only lasts while the window is open.
        if self.search:GetText() ~= "" then self.search:SetText("") end
        self.match = nil
        if self.chip then Window.PickChip(self, nil, true) end
        self.search:ClearFocus()
        Window.SyncFilters(self)
        -- Still shown itself: the whole UI hid over it (a cutscene, Alt-Z), which
        -- isn't closing it.
        if not self:IsShown() then ns.Items.SeeAll(self) end
    end)
    -- On open, lay out and fill whatever changed while closed and wasn't already
    -- done in the background (Prep.lua). New loot shines after the window has
    -- finished appearing, not while it's filled here.
    f:SetScript("OnShow", function(self)
        self.opening = true
        if self.stale then Window.Relayout(self) end
        Window.FillDirty(self)
        ns.Items.CheckIcons()   -- slots filled while closed whose picture came late
        self.opening = nil
        ns.Items.ShineNew(self)
        if spec.onShow then spec.onShow(self) end
    end)
    -- Fades in and out, Escape included. Must come after the scripts above since it
    -- hooks them. Fade only, never a lift: lifting moves every piece of every slot
    -- each frame (about 10 fps), and pinning the grid for a lift re-placed them all
    -- on every open (about 280 ms frozen).
    f.padSecond = true   -- opened with the character window, which keeps the D-pad
    f.padFirst = function() return Window.FirstSlot(f) end   -- start on the items, not the tools above them
    Window.PadSetup(f)
    -- The game's bag sounds, heard when soft UI sounds are off.
    if f.kind == "bag" then f.duiGameSounds = { open = "IG_BACKPACK_OPEN", close = "IG_BACKPACK_CLOSE" } end
    if DUI.Motion then DUI.Motion.Window(f) end
    ns.windows[#ns.windows + 1] = f
    return f
end

-- The corner grip: dragging sideways adds or takes away whole columns (the
-- Columns slider's setting), and the height keeps fitting the items, so nothing
-- is ever hidden. The new count lays out live and is saved on release;
-- right-click puts the default back.
Window.COLUMNS_MIN = 6
function Window.ColumnsMax(f) return f.prefix == "" and 20 or 24 end

function Window.Grip(f)
    local base   -- the drag's start: width and columns
    local function cfg() return f.Cfg() end
    -- While dragging, the layout reads the dragged count instead of the setting.
    local plainCfg = f.Cfg
    function f.Cfg()
        local c = plainCfg()
        if not f.dragColumns then return c end
        return setmetatable({ columns = f.dragColumns }, { __index = c })
    end
    local function columnsAt(w)
        local c = cfg()
        local step = (tonumber(c.iconSize) or 37) + (tonumber(c.spacing) or 0)
        local n = base.cols + math.floor((w - base.w) / step + 0.5)
        return math.max(Window.COLUMNS_MIN, math.min(Window.ColumnsMax(f), n))
    end
    DUI.Win.Grip(f, {
        fit = true, min = { 1, 1 },
        place = function() save(f); Window.Place(f) end,
        resized = function(w, _, live)
            if not base then
                base = { w = f:GetWidth(), cols = math.floor(tonumber(cfg().columns) or 10) }
            end
            local n = columnsAt(w)
            if live then
                -- A fight holds layouts until it ends, so the drag shows nothing then.
                if n ~= (f.dragColumns or base.cols) and not InCombatLockdown() then
                    f.dragColumns = n
                    Window.Relayout(f, true, true)   -- same items, only their spots move
                end
                return
            end
            f.dragColumns, base = nil, nil
            if n ~= math.floor(tonumber(cfg().columns) or 0) then f.Set("columns", n) end
        end,
        reset = function()
            local d = ns.DEFAULTS
            if f.prefix ~= "" then d = d[string.match(f.prefix, "^(.-)%.$")] end
            if d and d.columns then f.Set("columns", d.columns) end
        end,
    })
    -- Inside the corner's margin, clear of the money beside it.
    f.grip:SetSize(Window.EDGE - 2, Window.EDGE - 2)
    f.grip:ClearAllPoints()
    f.grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
end

-- ---------------------------------------------------------------------
-- A controller: the game's bag buttons (ContainerFrameCombinedBagsMixin's
-- SetupGamepad). A picks the item up, X does what a right click does (use,
-- equip, sell, open, read, move to or from the bank), Y has more actions,
-- LB and RB jump between the groups (the search is every window's).
-- ---------------------------------------------------------------------

local function padItem(b)
    if type(b) ~= "table" or not b.GetID or type(b.GetParent) ~= "function" then return nil end
    local holder = b:GetParent()
    local bag = b.GetBagID and b:GetBagID() or (holder and holder.GetID and holder:GetID())
    local slot = b:GetID()
    if type(bag) ~= "number" or type(slot) ~= "number" or (ns.Saved and ns.Saved.Is(bag)) then return nil end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if type(info) ~= "table" or not info.itemID then return nil end
    return info, bag, slot
end

-- What a right click does to this item here, in the game's own words.
function Window.PadUseLabel(f, b)
    local info, bag, slot = padItem(b)
    if not info then return nil end
    if f.kind == "bank" then return L["To your bags"] end
    if ns.Bank and ns.Bank.open then return L["To the bank"] end
    local merchant = _G.MerchantFrame
    if merchant and merchant:IsShown() then
        -- The buyback tab: the game's right click does nothing there.
        if merchant.selectedTab == 2 then return nil end
        if not info.hasNoValue then return CONTEXT_ACTION_LABEL_SELL or L["Sell"] end
    end
    if info.hasLoot then return CONTEXT_ACTION_LABEL_OPEN or L["Open"] end
    if info.isReadable then return CONTEXT_ACTION_LABEL_READ or L["Read"] end
    local link = info.hyperlink
    if link and C_Item.IsEquippableItem and C_Item.IsEquippableItem(link) then return CONTEXT_ACTION_LABEL_EQUIP or L["Equip"] end
    if C_Item.GetItemSpell and C_Item.GetItemSpell(info.itemID) then return CONTEXT_ACTION_LABEL_USE or L["Use"] end
    -- An item that starts a quest has no use spell, but using it starts the
    -- quest. The game's footer offers Use for anything IsUsableItem allows.
    local quest = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
    if type(quest) == "table" and quest.questID and not quest.isActive then return CONTEXT_ACTION_LABEL_USE or L["Use"] end
    if C_Item.IsUsableItem and C_Item.IsUsableItem(info.itemID) then return CONTEXT_ACTION_LABEL_USE or L["Use"] end
    return nil
end

-- Deletes the item once the menu row has asked twice. The game's own delete
-- question can't be used: it opens inside the call that asks for it, so asked
-- from here it carries Daylight UI's taint, and with the controller UI on its
-- focus then breaks the controller for the rest of the session.
function Window.PadDestroy(b)
    local info, bag, slot = padItem(b)
    if not info or InCombatLockdown() or not (ItemLocation and C_Item.DeleteItem) then return end
    local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
    if guid then C_Item.DeleteItem(guid) end
end

-- How many to split off, picked from a second menu, as the mouse's split box
-- needs typing.
function Window.PadSplit(b)
    local info, bag, slot = padItem(b)
    if not info or info.isLocked then return end
    local keys, values = {}, {}
    local half = math.floor((info.stackCount or 0) / 2)
    for _, n in ipairs(ns.Stack.SplitAmounts(info.stackCount)) do
        keys[#keys + 1] = n
        values[n] = n == half and string.format(L["%d (half)"], n) or tostring(n)
    end
    if #keys == 0 then return end
    DUI.Widgets.OpenMenu(b, keys, values, nil, function(n)
        if not ns.Stack.SplitInto(bag, slot, n) then DUI.ShowError(ERR_INV_FULL or L["Your bags are full."]) end
    end)
end

-- Whether the pet will eat the item in this slot now, as the game's bag asks
-- before offering Feed Pet (ContainerFrame.lua Gamepad_IsFeedToPetValid).
Window.FEED_PET = 6991
function Window.PetEats(info)
    if not (ns.FeedPet and ns.FeedPet.Known()) or not UnitExists("pet") then return false end
    local can = C_PetInfo and C_PetInfo.CanPetEatItem
    if type(can) ~= "function" or not can(info.itemID) then return false end
    local usable = C_Spell and C_Spell.IsSpellUsable
    if type(usable) == "function" then
        local yes = usable(Window.FEED_PET)
        if issecretvalue and issecretvalue(yes) then return false end
        return yes == true
    end
    return true
end

function Window.PadMore(b)
    local info, bag, slot = padItem(b)
    if not info then return end
    local keys, values = {}, {}
    -- Feeding casts Feed Pet on the food, which only a secure button can do: A
    -- on the row clicks one (W.OpenMenu's secure rows). The game's bag drops
    -- the food on the pet instead, but that runs as its own untainted code.
    local feed = Window.PetEats(info)
    if feed then
        keys[#keys + 1] = "feed"
        values.feed = CONTEXT_ACTION_LABEL_FEED_TO_PET or L["Feed Pet"]
    end
    if (info.stackCount or 0) > 1 and not info.isLocked then
        keys[#keys + 1] = "split"
        values.split = L["Split stack"]
    end
    -- The game offers this for anything IsUsableItem allows, a quest starter too.
    if (C_Item.GetItemSpell and C_Item.GetItemSpell(info.itemID))
        or (C_Item.IsUsableItem and C_Item.IsUsableItem(info.itemID)) then
        keys[#keys + 1] = "bind"
        values.bind = CONTEXT_ACTION_LABEL_BIND_TO_GAMEPAD_ACTION_BAR or L["Put on a controller bar"]
    end
    -- Destroy asks again on the row itself ("Click again") before it goes through.
    keys[#keys + 1] = "destroy"
    values.destroy = CONTEXT_ACTION_LABEL_DESTROY_ITEM or L["Destroy"]
    if info.hyperlink then
        keys[#keys + 1] = "share"
        values.share = SHARE_IN_CHAT or L["Share in chat"]
    end
    DUI.Widgets.OpenMenu(b, keys, values, nil, function(k)
        if k == "bind" then
            DUI.Pad.BindAction({ icon = info.iconFileID, name = info.hyperlink,
                pickup = function() C_Item.PickupItem(info.itemID) end })
        elseif k == "destroy" then
            Window.PadDestroy(b)
        elseif k == "share" then
            DUI.Pad.Share(info.hyperlink, b)
        elseif k == "split" then
            -- A frame later: the first menu is still closing.
            C_Timer.After(0, function() Window.PadSplit(b) end)
        end
    end, nil, { confirm = { destroy = true }, secure = feed and function(k)
        if k ~= "feed" then return nil end
        return { type = "spell", spell = Window.FEED_PET, ["target-bag"] = bag, ["target-slot"] = slot }
    end or nil })
end

-- The groups' headings, as stops LB and RB move the D-pad to.
local function padGroups(f)
    local heads = {}
    for _, h in ipairs(f.headings or {}) do
        if h:IsVisible() and type(h:GetTop()) == "number" then heads[#heads + 1] = h end
    end
    table.sort(heads, function(a, b)
        local ta, tb = a:GetTop(), b:GetTop()
        if ta ~= tb then return ta > tb end
        return a:GetLeft() < b:GetLeft()
    end)
    local at = DUI.Pad.Stop()
    local top, left = at and at.GetTop and at:GetTop(), at and at.GetLeft and at:GetLeft()
    local out, here = {}, nil
    for i, h in ipairs(heads) do
        out[i] = { Click = function() DUI.Pad.Settle(h) end }
        if at == h then
            here = i
        elseif type(top) == "number" and type(left) == "number" and h:GetTop() >= top and h:GetLeft() <= left + 1 then
            here = i
        end
    end
    return out, here
end

-- Windows where a right click on an item hands it over (deposit, attach, post,
-- trade, upgrade) instead of using it. From the game's own right click
-- (ContainerFrameItemButtonMixin:OnModifiedClick, ContainerFrame.lua), plus the
-- windows that take an item through it.
Window.HAND_OVER = { "BankFrame", "GuildBankFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "AuctionFrame",
                     "ItemUpgradeFrame", "ObliterumForgeFrame", "ChallengesKeystoneFrame", "AzeriteRespecFrame",
                     "RuneforgeFrame", "ScrappingMachineFrame", "ItemInteractionFrame" }

-- Whether a right click on this item, here and now, hands it over instead of
-- using it: then only the item button's own click does the right thing. One
-- check for the controller's X and the mouse's right click (Items.UseOver).
function Window.HandsOver(info)
    if ns.Bank and ns.Bank.open then return true end
    local merchant = _G.MerchantFrame
    if merchant and merchant:IsShown() then
        -- The buyback tab: the game's click does nothing. Otherwise an item
        -- with a value is sold; one without is used, as anywhere else.
        if merchant.selectedTab == 2 then return true end
        if not (info and info.hasNoValue) then return true end
    end
    for _, frameName in ipairs(Window.HAND_OVER) do
        local frame = _G[frameName]
        if type(frame) == "table" and frame.IsShown and frame:IsShown() then return true end
    end
    return false
end

-- What X does in the game's own words when the item is used where it is.
local USED_IN_PLACE = {
    [CONTEXT_ACTION_LABEL_USE or L["Use"]] = true, [CONTEXT_ACTION_LABEL_EQUIP or L["Equip"]] = true,
    [CONTEXT_ACTION_LABEL_OPEN or L["Open"]] = true, [CONTEXT_ACTION_LABEL_READ or L["Read"]] = true,
}

-- X uses, equips, opens or reads an item by bag and slot, the way a macro's
-- /use does, not by clicking this bag's item button. The button is this
-- addon's, so the game's click code runs tainted, and so does every event the
-- use fires inside it (CURRENT_SPELL_CAST_CHANGED, ITEM_LOCK_CHANGED): the
-- game's bag frames then call CloseAllBags tainted, and the controller refuses
-- SetPreferredGamepadInteractTarget until a reload. Where a right click hands the
-- item over (Window.HandsOver), X keeps the item button's own click: the secure
-- use would use or equip the item there instead. So does a locked slot
-- (Guard.lua): its click is switched off at a vendor and under Disenchant, and a
-- use by bag and slot would go around that.
function Window.PadUseSecure(window, slotButton)
    local label = Window.PadUseLabel(window, slotButton)
    if not label then return nil end
    local info, bag, slot = padItem(slotButton)
    if info and USED_IN_PLACE[label] and not slotButton.dluiGuarded and not Window.HandsOver(info) then
        -- A /use macro rather than the "item" action, which would equip a quest
        -- item you can wear instead of starting its quest (Items.UseOver).
        return { type = "macro", macrotext = "/use " .. bag .. " " .. slot }
    end
    return { type = "click", clickbutton = slotButton }
end

-- An enchant, oil or armor kit picked with X goes on to the character window,
-- as from the game's own bag: its click marks the pick as from a bag
-- (ItemButtonUtil.MarkItemSelectionFromBag) and the game then opens its
-- character window on ENCHANT_SPELL_SELECTED. X here uses the item by bag and
-- slot, which the game doesn't count as a bag pick. The event fires inside the
-- use, before X's follow-up, but either may come first, so each waits up to
-- Window.ENCHANT_WAIT seconds for the other.
Window.ENCHANT_WAIT = 0.5
local enchantAt, usedAt

local function openForEnchant()
    enchantAt, usedAt = nil, nil
    C_Timer.After(0, function()
        local CP = DUI.Char and DUI.Char.CharacterPage
        if CP and CP.OpenForEnchant then DUI.SafeCall(CP.OpenForEnchant) end
    end)
end

local function near(t) return t ~= nil and GetTime() - t <= Window.ENCHANT_WAIT end

function Window.PadUsed()
    if near(enchantAt) then return openForEnchant() end
    usedAt = GetTime()
end

function Window.EnchantPicked()
    if near(usedAt) then return openForEnchant() end
    enchantAt = GetTime()
end

-- A on a spell button in the tool row (Disenchant.lua) casts it. The button
-- itself casts nothing: the mouse clicks a secure one laid over it, which the
-- D-pad never lands on. While Disenchant stays on, A stays a plain press, which
-- turns it off.
function Window.PadTool(f, b)
    if type(b) ~= "table" then return nil end
    for _, tool in ipairs({ ns.Disenchant, ns.Comprehend, ns.PickLock, ns.FeedPet }) do
        if b == f[tool.KEY] then
            if tool.on or not tool.Known() then return nil end
            return { type = "spell", spell = tool.SPELL }
        end
    end
    return nil
end

function Window.PadSetup(f)
    if not Window.enchantWatched then
        Window.enchantWatched = true
        DUI.RegisterEvent("ENCHANT_SPELL_SELECTED", Window.EnchantPicked)
    end
    f.padKeys = {
        { key = "X", label = function(b) return Window.PadUseLabel(f, b) end, button = "RightButton",
          secure = function(slotButton) return Window.PadUseSecure(f, slotButton) end,
          after = Window.PadUsed },
        -- Not the game's CONTEXT_ACTION_LABEL_MORE_ACTIONS: in Russian it says "Of details".
        { key = "Y", label = L["More"],
          when = function(b) return padItem(b) ~= nil end, run = Window.PadMore },
        -- An item held: B puts it back before it closes anything, as the game's bag.
        { key = "B", follow = true, label = FRAME_ACTION_BACK or BACK or L["Back"],
          when = function() return type(CursorHasItem) == "function" and CursorHasItem() == true end,
          run = function() ClearCursor() end },
        { key = "A", label = CONTEXT_ACTION_LABEL_CAST or L["Cast@@action"],
          secure = function(b) return Window.PadTool(f, b) end },
    }
    f.padTabs = function() return padGroups(f) end
    f.padTabsLabel = L["Groups"]
end

-- The item at the top left of the grid.
function Window.FirstSlot(f)
    local best, top, left
    for _, s in ipairs(f.set.Slots()) do
        local b = s.button
        if b:IsShown() then
            local t, l = b:GetTop(), b:GetLeft()
            if t and l and (not best or t > top or (t == top and l < left)) then
                best, top, left = b, t, l
            end
        end
    end
    return best
end

-- The row starts at the window's edge, or left of the bank button with the
-- header off; the search ends at its leftmost tool.
function Window.LayoutTools(f)
    local row = f.toolRow
    f.layingTools = true
    row:ClearAllPoints()
    if f.noHeader and f.bankButton then row:SetPoint("RIGHT", f.bankButton, "LEFT", -4, 0)
    else row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Window.EDGE, -(Window.Top(f) + Window.GAP)) end
    row.Layout()
    f.layingTools = nil
    if row.first then f.search:SetPoint("RIGHT", row.first, "LEFT", -Window.SEARCH_GAP, 0)
    elseif f.noHeader and f.bankButton then f.search:SetPoint("RIGHT", f.bankButton, "LEFT", -Window.SEARCH_GAP, 0)
    else f.search:SetPoint("RIGHT", f, "RIGHT", -Window.EDGE, 0) end
end

-- A tool button came or went outside a full layout. The box stretches by its
-- anchor; the filters in its place flow by width, so they are laid out again.
function Window.ToolsChanged(f)
    Window.LayoutTools(f)
    if f.searchLaid ~= false or not f.filtersLaid or Window.ToolsTaken(f) == f.toolsTakenLaid then return end
    DUI.SafeCall(Window.Relayout, f, true, true)
end

-- How far in from the window's right edge the search box, or the filters in its
-- place, have to stop. Read from the frames' real edges, so it holds however the
-- tools are anchored; both edges move together while the window's width eases.
function Window.ToolsTaken(f)
    local leftmost = f.toolRow.first and f.toolRow or f.noHeader and f.bankButton
    if not leftmost then return Window.EDGE end
    local right, left = f:GetRight(), leftmost:GetLeft()
    if not (right and left) then return Window.EDGE end
    return right - left + Window.SEARCH_GAP
end

-- The width the tool row leaves left of its buttons, where the search box sits,
-- for a window whose slots are width wide.
function Window.ToolRowRoom(f, width)
    f.toolsTakenLaid = Window.ToolsTaken(f)
    return width + Window.EDGE + Window.Inset(f) - f.toolsTakenLaid
end

-- The Combine stacks button: there while its option is on and the view groups
-- items, lit while stacks show combined.
function Window.SyncCombine(f)
    local b = f.combineButton
    if not b then return end
    local want = f.toolRow.Wanted("combine")
    if want == (b.gone == true) then
        Window.ToolsChanged(f)
        if want and f:IsVisible() then
            DUI.Motion.Tween(b, 0, 1, DUI.Motion.FAST, function(a) b:SetAlpha(a) end)
        end
    end
    b.lit = ns.Layout.Combining()
    b.hover(b:IsMouseOver())
end

-- Turns Combine stacks on or off. Not with a trade, the mailbox or the auction
-- house open, where stacks show apart whatever the setting says.
function Window.ToggleCombine(f)
    if InCombatLockdown() then
        if UIErrorsFrame then UIErrorsFrame:AddExternalErrorMessage(ERR_NOT_IN_COMBAT or L["Not in combat."]) end
        return
    end
    if next(ns.Layout.apart) ~= nil then return end
    Window.SortTouched(f)
    f.Set("combineStacks", ns.Setting("combineStacks") == false)
end

-- A chip shows only its groups; nothing picked shows everything. Custom groups
-- belong to All only. Recent is judged item by item (Window.ItemInChip).
function Window.InChip(f, key)
    local id = f and f.chip
    if not id then return true end
    for _, c in ipairs(Window.CHIPS) do
        if c.id == id then
            for _, g in ipairs(c.groups or {}) do if g == key then return true end end
        end
    end
    return false
end

-- Whether an item shows under the picked chip. New loot is judged by the group
-- it falls in once it's no longer new, so a fresh weapon still shows under Gear.
function Window.ItemInChip(f, facts, section)
    if not (f and f.chip) then return true end
    return Window.InChip(f, ns.Categories.Assign(facts, section, true))
end

-- animate: a click grows the picked word's underline in.
function Window.PaintChips(f, animate)
    for _, b in ipairs(f.chips or {}) do b.Pick(b.id == (f.chip or "all"), animate) end
end

-- Whether the search has focus or text.
function Window.SearchInUse(f)
    local eb = f.search
    if not eb then return false end
    local t = eb:GetText()
    return (type(t) == "string" and t ~= "") or eb:HasFocus() == true
end

-- The bag's switch hides the search box in every window; a search started some
-- other way (OC.ShowItem) shows it again until it's cleared.
function Window.SearchShown(f)
    return ns.Setting("showSearch") ~= false or Window.SearchInUse(f)
end

-- The filters show while the search is in use or a filter is picked, and always
-- while they stand in for a hidden search box.
function Window.FiltersWanted(f)
    return f.chip ~= nil or Window.SearchInUse(f) or not Window.SearchShown(f)
end

-- Shows or hides the search box when that changed, fading as the filters do when
-- the layout eases. The filters follow, as they take the box's place.
function Window.LayoutSearch(f, eases)
    local shown = Window.SearchShown(f)
    if f.searchLaid == shown then return end
    f.searchLaid = shown
    f.filtersShown = Window.FiltersWanted(f)
    local M = DUI.Motion
    if shown then
        M.AlphaTo(f.search, 1, eases and M.NORMAL or 0)
    else
        M.AlphaTo(f.search, 0, eases and M.FAST or 0, true)
    end
end

function Window.OverFilters(f)
    for _, b in ipairs(f.chips or {}) do
        if b:IsVisible() and b:IsMouseOver() then return true end
    end
    return false
end

-- Shows or hides the filters when that changed, laying the window out again,
-- eased as a fold is. Closed, it lays out at once so the next open has no room
-- left for them.
function Window.SyncFilters(f)
    local want = Window.FiltersWanted(f)
    if want == (f.filtersShown or false) and Window.SearchShown(f) == f.searchLaid then return end
    f.filtersShown = want
    if not f.items then return end
    if not f:IsShown() then
        if not f.stale then DUI.SafeCall(Window.Relayout, f, true, true) end
        return
    end
    ns.Layout.easing = true
    DUI.SafeCall(Window.Relayout, f, true, true)
    ns.Layout.easing = false
end

-- Picks a chip (nil or "all" = everything). The grid view dims at once; the
-- categories view lays out again, gliding like a fold. quiet: closing, so the
-- categories view lays out on the next open instead of now.
function Window.PickChip(f, id, quiet)
    if id == "all" then id = nil end
    if f.chip == id then return end
    if not quiet then Window.SortTouched(f) end
    f.chip = id
    Window.PaintChips(f, not quiet)
    if ns.Layout.Grouped(f.Setting("view")) then
        -- One layout for both the filter and the filters' row.
        f.filtersShown = Window.FiltersWanted(f)
        if quiet then
            f.stale = true
            return
        end
        ns.Layout.easing = true
        DUI.SafeCall(Window.Relayout, f)
        ns.Layout.easing = false
    else
        Window.MatchAll(f)
        Window.SyncFilters(f)
    end
end

-- Where the filters' lines go: under the tool row, or with the search box hidden,
-- the first line in the box's place left of the buttons and the rest under the
-- row. Y(line) is a line's top, Width(line) how far right it reaches from the
-- edge, and Wraps whatever is width bw at x no longer fits on its line. endX
-- and endLine, where the filters end, are for the layout to fill in.
function Window.FilterLines(f, width)
    local TAB_H = DUI.Widgets.TAB_H
    local row = -(Window.Top(f) + Window.GAP)
    local under = row - Window.ROW - Window.GAP
    local lines = { onRow = not Window.SearchShown(f), endX = 0, endLine = 0 }
    local room = lines.onRow and Window.ToolRowRoom(f, width) or width
    function lines.Width(line) return line == 0 and room or width end
    function lines.Y(line)
        if not lines.onRow then return under - line * TAB_H end
        if line == 0 then return row + (TAB_H - Window.ROW) / 2 end
        return under - (line - 1) * TAB_H
    end
    -- The first word on a line that starts under the row always stays on it.
    function lines.Wraps(x, bw, line)
        return x + bw > lines.Width(line) and (x > 0 or (line == 0 and lines.onRow))
    end
    -- The room the lines under the tool row take, with the gap below them.
    function lines.Below(line)
        local n = lines.onRow and line or line + 1
        return n > 0 and n * TAB_H + Window.GAP or 0
    end
    return lines
end

-- Places the filters in as many lines as the grid's width needs and moves the
-- slots below them. Returns the room they take under the tool row, 0 while
-- hidden. When the layout eases they fade in dropping a little and fade out
-- where they are; otherwise they come and go at once.
function Window.LayoutChips(f, width)
    local M = DUI.Motion
    local lines = Window.FilterLines(f, width)
    local top = -(Window.Top(f) + Window.GAP + Window.ROW + Window.GAP)
    local on = f.filtersShown == true
    local eases = ns.Layout.Eases(f)
    local was = f.filtersLaid
    f.filtersLaid = on
    local h = 0
    if on then
        local x, line, lastX = 0, 0, 0
        for _, b in ipairs(f.chips or {}) do
            local bw = b:GetWidth()
            if lines.Wraps(x, bw, line) then x, line = 0, line + 1 end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", Window.EDGE + x, lines.Y(line))
            lastX = x + bw + Window.FILTER_GAP
            x = lastX
            if not was and eases then
                b:SetAlpha(0)
                M.AlphaTo(b, 1, M.NORMAL)
                DUI.Win.Feel.Glide(b, 0, ns.Layout.FOLD_DROP, M.NORMAL)
            elseif not was then
                M.AlphaTo(b, 1, 0)
            end
        end
        lines.endX, lines.endLine = lastX, line
        line = line + ns.Move.Place(f, true, lines, eases)
        h = lines.Below(line)
    else
        ns.Move.Place(f, false, lines, eases)
        for _, b in ipairs(f.chips or {}) do
            if was and eases then
                M.AlphaTo(b, 0, M.FAST, true)
            else
                DUI.Win.Feel.Settle(b)
                M.AlphaTo(b, 0, 0, true)
            end
        end
    end
    f.items:ClearAllPoints()
    -- The list's column heads sit above its rows (listLead), outside what scrolls.
    f.items:SetPoint("TOPLEFT", f, "TOPLEFT", Window.EDGE + Window.Inset(f), top - h - (f.listLead or 0))
    return h
end

-- The Shelf starts a little in so a heading's chevron has room in the margin.
function Window.Inset(f)
    local cfg = f.Cfg and f.Cfg()
    -- The list keeps its chevrons inside its own width, as it cuts off what's outside.
    return cfg and cfg.view == "categories" and ns.Layout.SHELF_INSET or 0
end

-- The filter words under the search, one W.Tab per CHIPS entry, hidden at rest.
Window.FILTER_GAP = DUI.Win.TAB_GAP
function Window.Chips(f)
    f.chips = {}
    for _, c in ipairs(Window.CHIPS) do
        local b = DUI.Widgets.Tab(f, CHIP_LABEL[c.id](), { size = DUI.Win.TAB_SIZE })
        b.id = c.id
        b.FitWidth()
        b:SetScript("OnClick", function()
            Window.PickChip(f, c.id)
            Window.SyncFilters(f)
            ns.Move.Queue()
        end)
        -- After Escape or Enter left the search with the mouse resting here, the
        -- row waited for this word's click; the mouse leaving decides instead.
        b:HookScript("OnLeave", function()
            if not f.search:HasFocus() then Window.SyncFilters(f) end
        end)
        b:Hide()
        f.chips[#f.chips + 1] = b
    end
    Window.PaintChips(f)
end

-- The room above the tool row: the whole header, or with the bag's header
-- turned off only enough for the accent line, the search at the very top.
function Window.Top(f)
    return f.noHeader and (Window.EDGE - Window.GAP) or Window.TITLE
end

-- Whether the window shows its header. Only the bag can turn it off.
function Window.HeaderShown(f)
    f.noHeader = f.spec.headerOption and f.Setting("showHeader") == false or nil
    return not f.noHeader
end

-- Shows or hides the bag's header: portrait, title and free count. Without it
-- the close X joins the tool row with a small bank button beside it, and the
-- window drags from anywhere that isn't a slot or button.
function Window.ApplyHeader(f)
    if not f.spec.headerOption then return end
    local shown = Window.HeaderShown(f)
    if f.headerLaid == shown then return end
    f.headerLaid = shown
    local hasArt = f.portrait:GetTexture() ~= nil
    f.portrait:SetShown(shown and hasArt)
    f.portraitRim:SetShown(shown and hasArt)
    f.title:SetShown(shown)
    if f.sub then f.sub:SetShown(shown) end
    if f.rule then f.rule:SetShown(shown) end
    if f.portraitButton then f.portraitButton:SetShown(shown) end
    f.handle:SetShown(shown)
    if not shown and not f.bankButton then
        local b = iconButton(f, Window.BANK_ICON)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, button)
            if button ~= "RightButton" then ns.Viewer.ToggleBank()
            elseif ns.Viewer.On() then ns.Viewer.OpenAlts() end
        end)
        tip(b, BANK or L["Bank"], L["Your bank, from anywhere."], function()
            return ns.Viewer.On() and L["Right-click: your alts"] or nil
        end)
        f.bankButton = b
    end
    local close = f.close
    close:ClearAllPoints()
    if shown then
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", DUI.Win.CLOSE_X, DUI.Win.CloseY(false))
        if f.bankButton then f.bankButton:Hide() end
        f:SetScript("OnDragStart", nil)
        f:SetScript("OnDragStop", nil)
        f:SetScript("OnMouseUp", nil)
    else
        close:SetPoint("RIGHT", f, "TOPRIGHT", -Window.EDGE + 4, -(Window.Top(f) + Window.GAP + Window.ROW / 2))
        f.bankButton:ClearAllPoints()
        f.bankButton:SetPoint("RIGHT", close, "LEFT", -2, 0)
        f.bankButton:Show()
        -- With no title bar the window itself is the handle.
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.handle:GetScript("OnDragStart"))
        f:SetScript("OnDragStop", f.handle:GetScript("OnDragStop"))
        f:SetScript("OnMouseUp", f.handle:GetScript("OnMouseUp"))
    end
    f.search:SetPoint("TOPLEFT", f, "TOPLEFT", Window.EDGE, -(Window.Top(f) + Window.GAP))
    Window.LayoutTools(f)
end

-- A right-click on the bag's portrait drops a small menu under it: the bank
-- and, while the viewer is on, the alts. spec: title, hint (text or functions),
-- items() returning the menu's keys and labels, pick(key).
function Window.PortraitMenu(f, spec)
    local b = CreateFrame("Button", nil, f)
    b:SetAllPoints(f.portrait)
    b:SetFrameLevel(f.handle:GetFrameLevel() + 2)
    b:RegisterForClicks("RightButtonUp")
    -- Dragging from the portrait still moves the window.
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() local fn = f.handle:GetScript("OnDragStart"); if fn then fn(f.handle) end end)
    b:SetScript("OnDragStop", function() local fn = f.handle:GetScript("OnDragStop"); if fn then fn(f.handle) end end)
    b:SetScript("OnClick", function(self, button)
        if button ~= "RightButton" then return end
        local keys, values = spec.items()
        DUI.Widgets.OpenMenu(self, keys, values, nil, spec.pick)
    end)
    -- The rim warms to the accent while the mouse is on it.
    local over = 0
    local function paint(p)
        over = p
        local lo, r, g, bl = Style.BAND, Style.Accent()
        f.portraitRim:SetVertexColor(lo[1] + (r - lo[1]) * p, lo[2] + (g - lo[2]) * p, lo[3] + (bl - lo[3]) * p, 1)
    end
    b.hover = function(on)
        local M = DUI.Motion
        if M then M.Tween(f.portraitRim, over, on and 1 or 0, M.FAST, paint) else paint(on and 1 or 0) end
    end
    tip(b, spec.title, nil, spec.hint)
    f.portraitButton = b
    return b
end

-- How much gold to pick up, asked over the money in Daylight UI's own box (the
-- game asks in its PICKUP_MONEY pop-up, never opened from addon code), then on
-- the cursor as the game's MoneyInputFrame_PickupPlayerMoney does it.
function Window.PickUpMoney(f)
    if type(PickupPlayerMoney) ~= "function" then return end
    DUI.Widgets.Ask({ key = "pickUpMoney", text = L["Pick up how much?"],
        yes = L["Pick up"], no = CANCEL or L["Cancel"], money = { initial = 0 }, owner = f.money,
        width = DUI.Widgets.COINS.gold + 2 * DUI.Widgets.COINS.small + 2 * DUI.Widgets.COINS.gap
            + DUI.Widgets.COINS.glyph + 2 * DUI.Win.EDGE,
        onYes = function(copper)
            if copper > (GetMoney() or 0) then
                DUI.ShowError(ERR_NOT_ENOUGH_MONEY or L["You don't have enough money."])
                return
            end
            PickupPlayerMoney(copper)
        end })
end

function Window.Sort()
    if InCombatLockdown and InCombatLockdown() then return end
    if type(PlaySound) == "function" and SOUNDKIT and SOUNDKIT.UI_BAG_SORTING_01 then DUI.SafeCall(PlaySound, SOUNDKIT.UI_BAG_SORTING_01) end
    local f = ns.window
    ns.Keep.TellGame()
    if ns.Keep.Any() or ns.Keep.ToEnd() or ns.Keep.AnyMarkedJunk(f) then
        -- Its own rounds: held until they're done, or SORT_MAX at most.
        local hold = Window.BeginSort(f, false, true)
        return ns.Keep.Sort(function() if hold then Window.EndSort(f, nil, hold) end end)
    end
    Window.BeginSort(f, false)
    DUI.SafeCall(C_Container.SortBags)
end

-- A cleanup moves items through many bag updates, a few at a time. Filling and
-- laying out each one makes the icons flicker through every move, so an open
-- window holds them (f.sorting) until the bags have been still for SORT_SETTLE
-- seconds, or SORT_MAX at most, then plays it all as one glide: each item
-- slides from where it was to its new slot. The game's sort only asks the
-- server, so the first move can take a while: until one lands it waits up to
-- SORT_FIRST.
Window.SORT_SETTLE = 0.25
Window.SORT_FIRST = 1
Window.SORT_MAX = 3

-- When a hold lets go: never past SORT_MAX; not while a run started by the bags
-- (Keep, the merge on open) is still moving things (owners); SORT_FIRST after
-- asking the server, until its first move lands; then SORT_SETTLE after the
-- last move.
local function sortDue(s)
    local due = s.start + Window.SORT_MAX
    if s.owners > 0 then return due end
    if s.asked then return math.min(due, s.asked + Window.SORT_FIRST) end
    return math.min(due, s.last + Window.SORT_SETTLE)
end

local function sortSettled(f, s)
    if f.sorting ~= s then return end
    local now = GetTime()
    local due = sortDue(s)
    if now >= due then return Window.EndSort(f) end
    C_Timer.After(due - now, function() sortSettled(f, s) end)
end

local function checkSortIn(f, s, delay)
    C_Timer.After(math.max(0, delay), function() sortSettled(f, s) end)
end

-- Starts holding an open window for a cleanup, or joins the one already held.
-- quiet: lay it out at once at the end, no glide (the stacks merged as the bag
-- opens, while it's still fading in); false asks for the glide even when a
-- quiet one is held. owned: a run started by the bags (Keep, the merge on open) that
-- ends its part with EndSort(f, nil, hold); otherwise it's the game's sort,
-- which waits for the server. Returns the hold, nil when not holding: never in a
-- fight or under the client's restrictions, where the bag has to be right at once.
function Window.BeginSort(f, quiet, owned)
    if not f or f.spec.still then return end
    local now = GetTime()
    local s = f.sorting
    if not s then
        if not f:IsShown() or ns.Items.InCombat() or DUI.Restricted() then return end
        s = { start = now, last = now, quiet = quiet == true, owners = 0 }
        f.sorting = s
    elseif quiet == false then
        s.quiet = false
    end
    if owned then
        s.owners = s.owners + 1
    else
        s.start, s.asked, s.game = now, now, true
    end
    checkSortIn(f, s, sortDue(s) - now)
    return s
end

-- Lays the window out again and fills what changed, gliding when eased. Spots
-- held for items that left (Layout.Hold) close up too.
local function relayoutNow(f, eased)
    if not f:IsShown() then
        f.stale = true
        return
    end
    if InCombatLockdown and InCombatLockdown() then return Window.Changed(f) end
    local changed = f.set.Sync(f.items)
    ns.Layout.easing = eased
    DUI.SafeCall(Window.Relayout, f, true, not changed)
    ns.Layout.easing = false
    Window.FillDirty(f)
end

-- An eased layout of an open window from where everything shows now, closing up
-- the spots held for items that left.
function Window.EaseRelayout(f) relayoutNow(f, true) end

-- Ends a cleanup's hold: one layout and one fill. The slots still show what
-- they held when it began (nothing was filled or laid out since), so the glide
-- starts from there. With no bag changed, only fills held meanwhile are done.
-- instant: no glide (a fight is starting). hold: a run started by the bags is done
-- (BeginSort's owned); the hold waits on for any other run or the server.
function Window.EndSort(f, instant, hold)
    local s = f and f.sorting
    if not s or (hold and hold ~= s) then return end
    if hold then
        s.owners = math.max(0, s.owners - 1)
        if s.owners > 0 then return end
        if s.game then return checkSortIn(f, s, sortDue(s) - GetTime()) end
    end
    f.sorting = nil
    instant = instant or DUI.Restricted()
    if not (s.changed or f.stale) then return Window.FillDirty(f) end
    relayoutNow(f, not (s.quiet or instant))
end

-- Mid-cleanup a slot can still show the item it held before. The moment the
-- player reaches for one, the hold ends, so what they click is what they see.
function Window.SortTouched(f)
    if f and f.sorting then Window.EndSort(f) end
end

-- Puts an icon in the header's round portrait, cropped like our other icons.
function Window.SetPortrait(f, file, l, r, t, b)
    if not f.portrait then return end
    f.portrait:SetTexture(file)
    if l then f.portrait:SetTexCoord(l, r, t, b) else DUI.Style.CropIcon(f.portrait) end
    local on = file and not f.noHeader and true or false
    f.portrait:SetShown(on)
    f.portraitRim:SetShown(on)
end

-- The sub line under the title. The bag reads "<name> · 12 of 32 free", the bank
-- "12 of 32 free" (the number in the accent, warn or bad colors when low); the
-- viewer paints its own through spec.updateSub.
function Window.UpdateSub(f)
    if not f or not f.sub then return end
    DUI.Style.InkText(f.sub, "LABEL")
    if f.spec.updateSub then return f.spec.updateSub(f) end
    local bag = f.spec.kind == "bag"
    local free, total = f.set.Free(bag)
    if type(free) ~= "number" or type(total) ~= "number" or total == 0 then return f.sub:SetText("") end
    local role = bag and ((free <= Window.FREE_BAD and "BAD") or (free <= Window.FREE_WARN and "WARN")) or nil
    local hex = DUI.Win.Parts.Hex(role and DUI.Style.INK[role] or { DUI.Style.Pop() })
    local count = hex .. free .. "|r"
    local name = bag and DUI.UnitName("player", "player")
    -- A name can be secret in combat; it is only shown when it is plain text.
    if type(name) == "string" and not (issecretvalue and issecretvalue(name)) then
        f.sub:SetText(string.format(L["%s · %s of %d free"], name, count, total))
    else
        f.sub:SetText(string.format(L["%s of %d free"], count, total))
    end
end

-- Footer free slots and money (plus the window's own pieces). Only while shown;
-- opening fills the footer (FillDirty).
local updateFooter
function Window.UpdateFooter(f)
    f = f or ns.window
    if not f or not f:IsShown() then return end
    -- The junk, the cheapest one and the shards all ask about the same slots.
    ns.Items.HoldInfo(true)
    DUI.SafeCall(updateFooter, f)
    ns.Items.HoldInfo(false)
end

local function paintMoney(f)
    if f.spec.updateFooter then
        f.spec.updateFooter(f)
    else
        f.money:SetText(DUI.Widgets.Money(GetMoney and GetMoney() or 0))
    end
    if ns.Currency then ns.Currency.Update(f) end
end

-- Gold or a currency changed and no item did, so no slot is read.
function Window.UpdateMoney(f)
    if f and f:IsShown() then paintMoney(f) end
end

updateFooter = function(f)
    -- For the bag, count plain bags only (a profession bag only holds its own item
    -- type), so the count and its color match the data text. After it, each
    -- profession bag type's free slots in that type's color (the accent if it has
    -- none): "30 / 3".
    local bag = f.spec.kind == "bag"
    local free, total = f.set.Free(bag)
    if bag then
        local s = tostring(free)
        for _, e in ipairs(f.set.FreeSpecial()) do
            local c = ns.Items.BAG_COLORS[e.kind]
            local hex = DUI.Win.Parts.Hex(c and c.color or { DUI.Style.Pop() })
            s = s .. " / " .. hex .. e.free .. "|r"
        end
        DUI.Motion.Roll(f.free, s)   -- free slots roll as loot comes in and goes
    else
        DUI.Motion.Roll(f.free, string.format("%d / %d", free, total))
    end
    local role = "pop"   -- free slots use the accent, read at paint time
    if bag and type(free) == "number" then
        role = (free <= Window.FREE_BAD and "BAD") or (free <= Window.FREE_WARN and "WARN") or "pop"
    end
    DUI.Style.InkText(f.free, role)
    Window.UpdateFreeBar(f, free, total, role)
    paintMoney(f)
    Window.UpdateSell(f)
    if bag then
        ns.Junk.MarkCheapest(f)
        Window.UpdateShards(f)
    end
    Window.UpdateSub(f)
end

-- The bar fills with the slots in use and eases there; warn and bad colors
-- when the bag is nearly full, the accent otherwise.
function Window.UpdateFreeBar(f, free, total, role)
    local W = DUI.Widgets
    if type(free) ~= "number" or type(total) ~= "number" or total <= 0 then
        return Style.SetBarValue(f.freeBar, 0, true)
    end
    local c = (role == "BAD" or role == "WARN") and Style.INK[role] or nil
    if c then W.BarFrom(f.freeBar, c[1], c[2], c[3]) else W.BarAccent(f.freeBar) end
    Style.SetBarValue(f.freeBar, (total - free) / total, not f.freeBar:IsVisible())
end

-- Sell junk shows at a vendor while something is worth selling, and says what
-- it comes to.
function Window.UpdateSell(f)
    if not f.sellJunk then return end
    local list = ns.Junk.vendorOpen and ns.Junk.Items() or {}
    local total = 0
    for _, item in ipairs(list) do total = total + item.value end
    if #list > 0 then
        f.sellJunk.SetLabel(string.format(L["Sell junk · %s"], DUI.Widgets.Money(total, { color = false })))
    end
    DUI.Widgets.EaseShown(f.sellJunk, #list > 0)
end

-- One shard a click, so the button says so and counts down.
function Window.ShardLabel(n)
    return n == 1 and L["Delete 1 extra shard"] or string.format(L["Delete 1 of %d extra shards"], n)
end

-- One click, one shard (Junk.DeleteShards). The total is said once the last
-- extra one is gone or the button goes away.
function Window.DeleteShard(f)
    local done = ns.Junk.DeleteShards()
    if done > 0 then
        f.shardsDeleted = (f.shardsDeleted or 0) + done
        if DUI.Sound then DUI.Sound.Play("gone") end
    end
    Window.UpdateShards(f)
end

function Window.EndShards(f)
    f.shardsSure = nil
    local done = f.shardsDeleted or 0
    f.shardsDeleted = nil
    if done > 0 then
        DUI.Print(done == 1 and L["Deleted 1 Soul Shard."] or string.format(L["Deleted %d Soul Shards."], done))
    end
end

-- Delete extra shards shows while a warlock carries more Soul Shards than their
-- limit, left of Sell junk when that's up.
function Window.UpdateShards(f)
    local b = f and f.dropShards
    if not b then return end
    local n = ns.Junk.ExtraShards()
    if n > 0 and n ~= f.shardsExtra then
        f.shardsExtra = n
        if b.Disarm then b.Disarm() end
        b.Paint()
    end
    local E = Window.EDGE
    b:ClearAllPoints()
    if f.sellJunk and f.sellJunk:IsShown() then
        b:SetPoint("BOTTOMRIGHT", f.sellJunk, "BOTTOMLEFT", -Window.GAP, 0)
    else
        b:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -E, E + Window.FOOTER_ROW + Window.BAR_GAP)
    end
    if n == 0 and b.dluiShardsShown then Window.EndShards(f) end
    b.dluiShardsShown = n > 0
    DUI.Widgets.EaseShown(b, n > 0)
end

-- Keeping it up to date

-- Whether a window's slots can be laid out now: out of combat, or in combat if
-- the game's bag buttons aren't protected (the game lays out its own bags in combat).
function ns.CanLayout(f)
    if not (InCombatLockdown and InCombatLockdown()) then return true end
    for _, s in ipairs((f or ns.window).set.Slots()) do
        local ok, protected = pcall(s.button.IsProtected, s.button)
        if not ok or protected then return false end
        break
    end
    return true
end

-- Sizes a window from its grid. synced: slots were just synced (Window.Changed),
-- so skip that. moved: only items moved (same slots, same settings), so only
-- slots whose combined count changed or whose fill is stale get refilled;
-- otherwise every slot does.
local countBefore = {}
local relayout
function Window.Relayout(f, synced, moved)
    -- Each slot is read from the game once for the whole layout (Items.HoldInfo).
    ns.Items.HoldInfo(true)
    relayout(f, synced, moved)
    ns.Items.HoldInfo(false)
end

relayout = function(f, synced, moved)
    if not f or not ns.module then return end
    if f.sorting then
        -- A cleanup is moving things: its end lays everything out (Window.EndSort).
        f.stale = true
        return
    end
    if not ns.CanLayout(f) then
        DUI.AfterCombat(function() Window.Relayout(f) end, "bags:layout:" .. f.kind)
        return
    end
    f.stale = false
    if moved then
        wipe(countBefore)
        for _, s in ipairs(f.set.Slots()) do countBefore[s.button] = s.button.dluiCount or false end
    else
        Window.MarkDirty(f)
    end
    if not synced then f.set.Sync(f.items) end
    local w, h = ns.Layout.Apply(f, f.Cfg())
    if moved then
        for _, s in ipairs(f.set.Slots()) do
            -- A bag that didn't change can still hold an item its last fill missed. This
            -- layout shows it, so it needs its icon.
            if (s.button.dluiCount or false) ~= countBefore[s.button]
                or ns.Items.Outdated(s.button, ns.Items.InfoAt(s.bag, s.button:GetID())) then
                Window.MarkDirty(f, s.bag)
            end
        end
        wipe(countBefore)
    end
    -- Room for something shown in place of the slots (the bank's note).
    if f.spec.itemsMin then h = math.max(h, f.spec.itemsMin(f) or 0) end
    local E = Window.EDGE
    f.items:SetSize(w, math.max(h, 1))
    -- Header, tool row, filters (when shown), slots and footer, a gap between
    -- each; the footer sits on the edge.
    local W = w + E * 2 + Window.Inset(f)
    local Feel = DUI.Win.Feel
    local eases = ns.Layout.Eases(f)
    if not eases and Feel.Moving(f.items) then Feel.Settle(f.items) end
    local _, _, _, _, wasY = f.items:GetPoint(1)
    Window.LayoutSearch(f, eases)
    local chipH = Window.LayoutChips(f, w)
    local _, _, _, _, nowY = f.items:GetPoint(1)
    local H = Window.Top(f) + Window.GAP + Window.ROW + Window.GAP + chipH + (f.listLead or 0) + h + Window.GAP + Window.FOOTER + E
    -- An eased layout glides the window to its new size along with the slots
    -- (Layout.Ease); anything else snaps. When the filters come or go the grid
    -- glides from where it was on the same curve, so it never jumps.
    if eases then
        Feel.Size(f, W, H, DUI.Motion.NORMAL)   -- in step with the slots' Feel.Glide
        if type(wasY) == "number" and type(nowY) == "number" and not ns.Layout.Near(wasY, nowY) then
            Feel.Glide(f.items, 0, wasY - nowY, DUI.Motion.NORMAL)
        end
    else
        if Feel.Moving(f) then Feel.Settle(f) end
        f:SetSize(W, H)
    end
    if f.kind == "bag" and ns.Slots then ns.Slots.Layout() end
    Window.SyncCombine(f)
    if f.spec.afterLayout then f.spec.afterLayout(f) end
end

-- Ends every glide and fade in a window at once: its slots, the grid, its size.
function Window.Settle(f)
    if not f then return end
    ns.Layout.Settle(f)
    local Feel = DUI.Win.Feel
    if Feel.Moving(f.items) then Feel.Settle(f.items) end
    if Feel.Moving(f) then Feel.Settle(f) end
end

-- Marks what a window still needs to fill: f.dirty[bag] = true for one bag, or
-- every bag when bag is nil (f.dirtyAll). Filled on open, or earlier on idle
-- frames (Prep.lua).
function Window.MarkDirty(f, bag)
    if bag == nil then f.dirtyAll = true else f.dirty[bag] = true end
    if ns.Prep then ns.Prep.Dirtied(f, bag) end
end

-- Fills slots of the dirty bags (all of them for dirtyAll), and cooldowns if
-- one changed while closed.
function Window.FillDirty(f)
    if f.sorting then return end   -- filled when the cleanup ends
    local all, dirty = f.dirtyAll, f.dirty
    if all or next(dirty) then
        -- Only a shown tooltip follows its slot: a hidden one's owner can be a
        -- slot the mouse already left, and its refill would bring it back.
        local owner = GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() or nil
        for _, s in ipairs(f.set.Slots()) do
            if all or dirty[s.bag] then ns.Items.Fill(s.button, owner) end
        end
    end
    if f.cdDirty and not all then
        for _, s in ipairs(f.set.Slots()) do ns.Items.FillCooldown(s.button) end
    end
    if f.tintDirty and not all then
        for _, s in ipairs(f.set.Slots()) do ns.Items.Retint(s.button, f.tintDirty == "all") end
    end
    f.dirtyAll, f.cdDirty, f.tintDirty = false, false, nil
    wipe(dirty)
    Window.UpdateFooter(f)
end

-- Fills a window's shown slots from the game; if closed, only marks them. The
-- categories view also groups by contents, so it re-lays out too.
function Window.FillAll(f)
    if not f then return end
    if not f:IsShown() then
        if ns.Layout.Grouped(f.Setting("view")) then f.stale = true end
        Window.MarkDirty(f)
        return
    end
    f.dirtyAll = true
    Window.FillDirty(f)
end

-- New search text: each slot only dims or lights up (Items.Match), nothing is
-- filled or laid out (groups don't follow the search). Runs while closed too, so
-- clearing the search on close leaves nothing dimmed for the next open.
function Window.MatchAll(f)
    if not f then return end
    for _, s in ipairs(f.set.Slots()) do ns.Items.Match(s.button) end
end

-- Bags changed (`bags` = the changed ids, nil = maybe all). Resync pools and
-- layout if the slots changed, then fill those bags. The categories view and
-- grouped empty slots also depend on contents.
function Window.Changed(f, bags)
    if not f or f.spec.still then return end
    if f.sorting then
        if f:IsShown() and not (InCombatLockdown and InCombatLockdown()) and not DUI.Restricted() then
            -- Mid-cleanup: note it and wait for the bags to settle (Window.BeginSort).
            local s = f.sorting
            s.changed, s.last = true, GetTime()
            if s.asked then
                -- The server's first move: from now on it settles SORT_SETTLE after the last.
                s.asked = nil
                checkSortIn(f, s, Window.SORT_SETTLE)
            end
            if bags then
                for bag in pairs(bags) do Window.MarkDirty(f, bag) end
            else
                Window.MarkDirty(f)
            end
            return
        end
        -- A fight or the client's restrictions started (or the window closed): what
        -- was held is laid out and filled below, at once.
        f.sorting = nil
        f.stale = true
    end
    local changed, synced = false, false
    if not (InCombatLockdown and InCombatLockdown()) then
        changed, synced = f.set.Sync(f.items), true
    else
        -- The slots can't change in a fight (Sync waits for it to end), so the
        -- layout below skips its own Sync and refills only what moved.
        synced = true
        -- One cached function and key per window (loot in a fight calls this often).
        if not f.changedLater then
            f.changedLater = function() Window.Changed(f) end
            f.changedKey = "bags:changed:" .. f.kind
        end
        DUI.AfterCombat(f.changedLater, f.changedKey)
    end
    local laidOut = false
    local relay = changed or f.Setting("emptySlots") == "grouped" or ns.Layout.Grouped(f.Setting("view"))
    if relay and not changed and f:IsShown() and ns.Layout.Holds(f) then
        -- Open, and items only left (fast selling): slots stay put and the next open
        -- lays it out (Layout.Holds).
        relay = false
        f.stale = true
        for bag in pairs(ns.Layout.Hold(f)) do Window.MarkDirty(f, bag) end
    end
    if relay then
        if f:IsShown() or changed then
            laidOut = ns.CanLayout(f)
            -- Same slots: only the changed bags and moved counts refill. Loot
            -- while open glides the rest aside (never in a fight, see Layout.Eases).
            ns.Layout.easing = true
            DUI.SafeCall(Window.Relayout, f, synced, synced and not changed)
            ns.Layout.easing = false
        else
            f.stale = true
        end
    end
    if laidOut and changed then
        -- Relayout marked every bag dirty; a closed window fills them later.
        if f:IsShown() then Window.FillDirty(f) end
    elseif not bags then
        Window.FillAll(f)
    else
        for bag in pairs(bags) do Window.MarkDirty(f, bag) end
        if f:IsShown() then Window.FillDirty(f) end
    end
end

-- A slot that read empty while its item's data was still on the way is told
-- when the data comes (Items.Fill). Every stack of one item hears the same
-- answer at once, and the answers for different items (new loot, mail) come a
-- frame or a few apart, so they are gathered for LOAD_SETTLE seconds and taken
-- as one change. Only what arrived is redrawn: those slots are filled, and the
-- views where an item's arrival moves things (groups, grouped empty slots) are
-- laid out again with the same slots, refilling only what that moved. Before,
-- each answer refilled every slot of its bag. A slot that still reads empty has
-- nothing new to show and changes nothing.
Window.LOAD_SETTLE = 0.15
local function itemsArrived(f, waits)
    local arrived, bags = {}, {}
    for b, slots in pairs(waits) do
        for s in pairs(slots) do
            if s == true or ns.Items.InfoAt(b, s) then
                bags[b] = true
                if s ~= true then arrived[#arrived + 1] = { b, s } end
            end
        end
    end
    if next(bags) == nil then return end
    -- Closed (Prep fills it in the background), mid-cleanup or in a fight: the
    -- usual change, which knows how to wait for each.
    if #arrived == 0 or not f:IsShown() or f.sorting or (InCombatLockdown and InCombatLockdown())
        or not ns.CanLayout(f) then
        return Window.Changed(f, bags)
    end
    local owner = GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() or nil
    for _, at in ipairs(arrived) do
        local btn = f.set.Button(at[1], at[2])
        if btn then ns.Items.Fill(btn, owner) end
    end
    if ns.Layout.Grouped(f.Setting("view")) or f.Setting("emptySlots") == "grouped" then
        -- Filled first, so the layout finds them up to date and refills only the
        -- bags whose counts it changed (a stack joining another).
        ns.Layout.easing = true
        DUI.SafeCall(Window.Relayout, f, true, true)
        ns.Layout.easing = false
        Window.FillDirty(f)
    else
        Window.UpdateFooter(f)
    end
end

function Window.ItemLoaded(f, bag, slot)
    local waits = f.loadedSlots
    if not waits then
        waits = {}
        f.loadedSlots = waits
        C_Timer.After(Window.LOAD_SETTLE, function()
            f.loadedSlots = nil
            itemsArrived(f, waits)
        end)
    end
    local slots = waits[bag]
    if not slots then
        slots = {}
        waits[bag] = slots
    end
    slots[type(slot) == "number" and slot or true] = true
end

function ns.Relayout() for _, f in ipairs(ns.windows) do Window.Relayout(f) end end
function ns.FillAll() for _, f in ipairs(ns.windows) do Window.FillAll(f) end end

-- The game's new-item flags changed. Hovering a slot clears its flag (the
-- game's bag button calls C_NewItems.RemoveNewItem on every enter and every
-- tooltip refresh), so this comes with hovering fresh loot. Refilling every
-- slot then cost a hitch per hover: only slots whose flag differs from their
-- last fill are filled again, and never through the tooltip, which still shows
-- the same item.
function Window.NewFlagsChanged()
    local Items = ns.Items
    for _, f in ipairs(ns.windows) do
        if not f.spec.still then
            local live = f:IsShown() and not f.sorting
            local changed = false
            for _, s in ipairs(f.set.Slots()) do
                local btn = s.button
                if Items.IsNew(s.bag, btn:GetID()) ~= (btn.dluiNewFlag == true) then
                    changed = true
                    if live then Items.Fill(btn) else Window.MarkDirty(f, s.bag) end
                end
            end
            -- A closed grouped view sorts new items into Recent on its next open.
            if changed and not f:IsShown() and ns.Layout.Grouped(f.Setting("view")) then f.stale = true end
        end
    end
end

function ns.BagsChanged(bags) for _, f in ipairs(ns.windows) do Window.Changed(f, bags) end end

-- Re-checks usability and updates only the red tint (no fill). Out of combat
-- every slot (learning a recipe turns its other copies red, unlearning a skill
-- turns gear red); in combat only red slots and recipes (Items.Retint). A closed
-- window is marked and done later, like its cooldowns.
function ns.RecheckUnusable()
    local all = not ns.Items.InCombat()
    for _, f in ipairs(ns.windows) do
        if not f.spec.still then
            if f:IsShown() then
                for _, s in ipairs(f.set.Slots()) do ns.Items.Retint(s.button, all) end
            else
                f.tintDirty = (all or f.tintDirty == "all") and "all" or "red"
                if ns.Prep then ns.Prep.TintDirtied(f) end
            end
        end
    end
end

-- Cooldowns: shown windows' slots on the next frame (a cast can bring a burst
-- of these); closed ones are marked for later.
local function fillCooldowns()
    for _, f in ipairs(ns.windows) do
        if f:IsShown() and not f.sorting then
            for _, s in ipairs(f.set.Slots()) do ns.Items.FillCooldown(s.button) end
        elseif f.sorting then
            f.cdDirty = true    -- filled when the cleanup ends
        else
            f.cdDirty = true
            if ns.Prep then ns.Prep.CooldownsDirtied(f) end
        end
    end
end

local soon = DUI.Soon

local function registerEvents()
    -- Bags changed during a burst; only those get refilled.
    local changedBags = {}
    DUI.RegisterEvent("BAG_UPDATE", function(_, bag)
        if type(bag) == "number" then changedBags[bag] = true end
    end)
    DUI.RegisterEvent("BAG_UPDATE_DELAYED", function()
        ns.BagsChanged(next(changedBags) and changedBags or nil)
        wipe(changedBags)
    end)
    -- A bag was equipped or removed. Not PLAYER_EQUIPMENT_CHANGED: gear moving to or
    -- from a bag fires that bag's BAG_UPDATE, and the game's bags ignore it too.
    DUI.RegisterEvent("BAG_CONTAINER_UPDATE", function() ns.BagsChanged() end)
    -- Refill every slot once on the next frame (one fill, not one per event).
    local fillAll = soon(ns.FillAll)
    DUI.RegisterEvent("EQUIPMENT_SETS_CHANGED", fillAll)
    -- Level up: usability is re-checked during that one fill (a level only makes
    -- red items usable, so only those are read again).
    DUI.RegisterEvent("PLAYER_LEVEL_UP", function() ns.Items.ForgetUsable("red"); fillAll() end)
    DUI.RegisterEvent("INVENTORY_SEARCH_UPDATE", fillAll)
    DUI.RegisterEvent("BAG_NEW_ITEMS_UPDATED", soon(Window.NewFlagsChanged))
    -- A slot's quest mark (GetContainerItemQuestInfo: a quest item, or a quest it
    -- starts and whether that's in the log) only changes when a quest is accepted or
    -- leaves the log, not when an objective ticks (UNIT_QUEST_LOG_CHANGED). The
    -- game's bags make the same choice.
    DUI.RegisterEvent("QUEST_ACCEPTED", fillAll)
    DUI.RegisterEvent("QUEST_REMOVED", fillAll)
    -- Usability changed (skill up, recipe learned): re-check the red tint without a
    -- fill, since weapon skills go up often in combat.
    -- A skill point only turns red items usable, so only those are read again
    -- (each is a tooltip read, and crafting raises a skill on every make);
    -- an unlearned profession reads everything again.
    local recheck = soon(ns.RecheckUnusable)
    DUI.RegisterEvent("SKILL_LINES_CHANGED", function()
        ns.Items.ForgetUsable(not ns.Items.SkillsLost() and "red" or nil)
        recheck()
    end)
    DUI.RegisterEvent("NEW_RECIPE_LEARNED", function() ns.Items.ForgetUsable("recipes"); recheck() end)
    DUI.RegisterEvent("ITEM_LOCK_CHANGED", function(_, bag, slot)
        if type(slot) ~= "number" then return end
        for _, f in ipairs(ns.windows) do
            local btn = f.set.Button(bag, slot)
            if btn and f:IsShown() and not f.sorting then ns.Items.FillLocked(btn)
            elseif btn then Window.MarkDirty(f, bag) end
        end
    end)
    DUI.RegisterEvent("BAG_UPDATE_COOLDOWN", soon(fillCooldowns))
    DUI.RegisterEvent("ITEM_DATA_LOAD_RESULT", function(_, itemID) ns.Items.Loaded(itemID) end)
    -- An item's data asked for by something else (its tooltip on a hover) answers here.
    DUI.RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, itemID) ns.Items.Loaded(itemID) end)
    -- The junk coin follows the vendor's window, read a frame later so the
    -- window has opened or closed by then.
    local junkAgain = soon(function()
        for _, f in ipairs(ns.windows) do
            if not f.spec.still then
                for _, s in ipairs(f.set.Slots()) do ns.Items.FillJunk(s.button) end
            end
        end
    end)
    DUI.RegisterEvent("MERCHANT_SHOW", junkAgain)
    DUI.RegisterEvent("MERCHANT_CLOSED", junkAgain)
    -- A fight needs the bag right at once: a cleanup still held lands now, and
    -- anything still gliding or fading lands where it was going.
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
        for _, f in ipairs(ns.windows) do
            Window.EndSort(f, true)
            Window.Settle(f)
        end
    end)
    DUI.RegisterEvent("PLAYER_MONEY", function() for _, f in ipairs(ns.windows) do Window.UpdateMoney(f) end end)
    DUI.RegisterEvent("CURRENCY_DISPLAY_UPDATE", function() Window.UpdateMoney(ns.window) end)
end

-- The bag

local function bagWindow()
    local f = Window.Create({
        kind = "bag", name = Window.NAME, title = "Bags", set = ns.Bags, prefix = "",
        portrait = Window.BAGS_ICON,
        defaultPoint = Window.DEFAULT_POINT,
        onClose = function() ns.OpenClose.CloseAll() end,
        -- Stacks merged on open are held like a cleanup, but land without a glide:
        -- the bag is still fading in.
        onShow = function(f)
            local hold = Window.BeginSort(f, true, true)
            ns.Stack.Run(function() if hold then Window.EndSort(f, nil, hold) end end)
        end,
        onTitleRightClick = function() ns.Viewer.ToggleBank() end,
        headerOption = true,
        portraitMenu = {
            title = function() return L["Bags"] end,
            hint = function()
                return ns.Viewer.On() and L["Right-click: your bank and alts"] or L["Right-click: your bank"]
            end,
            items = function()
                local keys, values = { "bank" }, { bank = BANK or L["Bank"] }
                if ns.Viewer.On() then
                    keys[2] = "alts"
                    values.alts = L["Alts"]
                end
                return keys, values
            end,
            pick = function(key)
                if key == "bank" then ns.Viewer.OpenBank()
                elseif key == "alts" then ns.Viewer.OpenAlts() end
            end,
        },
        tools = {
            { key = "sort", icon = Window.SORT_ICON, title = BAG_CLEANUP_BAGS or L["Clean Up Bags"], onClick = function() Window.Sort() end,
              desc = function() return ns.Keep.SkippedText() end,
              hint = L["Right-click: choose bags Clean Up and Sell junk skip"],
              onRightClick = function(w) ns.Keep.CleanupMenu(w.sort) end },
            { key = "slotsButton", icon = Window.SLOTS_ICON, title = L["Bag slots"], desc = L["Show your bag slots: drag a bag out, or drop one in."],
              onClick = function(w)
                  Window.SortTouched(w)
                  w.Set("showSlots", not w.Setting("showSlots"))
              end },
            { key = "viewButton", icon = Window.VIEW_ICON, title = L["Shelf, grid or list"],
              desc = L["Switch between Shelf, grouped by kind, Grid, bag by bag, and List, a row per item."],
              onClick = function(w)
                  Window.SortTouched(w)
                  w.Set("view", Window.NextView(w.Setting("view")))
              end },
            { key = "combineButton", icon = Window.STACK_ICON, title = L["Combine stacks"],
              wanted = function(w) return ns.Setting("combineButton") == true and ns.Layout.Grouped(w.Setting("view")) end,
              desc = function()
                  if next(ns.Layout.apart) ~= nil then
                      return L["Stacks show on their own while you trade or have the mailbox or auction house open."]
                  end
                  if ns.Layout.Combining() then return L["On: stacks of one item show as one. Click to show each stack."] end
                  return L["Off: each stack shows on its own. Click to combine them."]
              end,
              onClick = function(w) Window.ToggleCombine(w) end },
            -- Last, next to the search. Each only shown to characters who know its
            -- spell (Disenchant.lua puts a secure button over it on hover).
            { key = "disenchantButton", icon = ns.Disenchant.ICON, title = ns.Disenchant.Title, wanted = ns.Disenchant.Known,
              desc = function()
                  if ns.Disenchant.on then return L["On: every item you click is disenchanted. Click to stop."] end
                  return L["Click, then click an item to disenchant it. Not during a fight."]
              end,
              hint = function()
                  if not ns.Disenchant.on then return L["Shift-click: keep it on for every item you click"] end
              end,
              onClick = function() ns.Disenchant.Clicked() end },
            { key = "comprehendButton", icon = ns.Comprehend.ICON, title = ns.Comprehend.Title, wanted = ns.Comprehend.Known,
              desc = L["Click, then click a scroll to comprehend it. Not during a fight."], onClick = function() end },
            { key = "pickLockButton", icon = ns.PickLock.ICON, title = ns.PickLock.Title, wanted = ns.PickLock.Known,
              desc = L["Click, then click a lockbox to pick its lock. Not during a fight."], onClick = function() end },
            { key = "feedPetButton", icon = ns.FeedPet.ICON, title = ns.FeedPet.Title, wanted = ns.FeedPet.Known,
              desc = L["Click, then click a food to feed your pet. Not during a fight."], onClick = function() end },
        },
    })
    ns.window = f
    return f
end

-- Build and refresh

function ns.Build(mod)
    ns.module = mod
    DUI.SafeCall(ns.UpgradeBank, DUI.DB.Active())
    if not mod.db.enabled then return end
    -- How many currencies the footer has room for: the character window's
    -- "Show in the backpack" switch stops there, as the game's does for its bag.
    DUI.BagCurrencyMax = ns.Currency.MAX
    -- Another window shows an item in the bag (the profession window's See in bag,
    -- the game's reagent menu on a controller): the bag opens with its name searched.
    DUI.BagsShowItem = function(name) ns.OpenClose.ShowItem(name) end
    DUI.AfterCombat(function()
        local f = bagWindow()
        if ns.Slots then ns.Slots.Create(f) end
        registerEvents()
        ns.Disenchant.Register(f)
        ns.Comprehend.Register(f)
        ns.PickLock.Register(f)
        ns.FeedPet.Register(f)
        ns.Prep.Start(f)
        ns.Junk.Register()
        ns.QuestNeed.Register()
        ns.ItemTree.Register()
        ns.Move.Register()
        ns.Guard.Register()
        ns.Layout.Register()
        ns.Keep.Register()
        -- This addon's search decides what dims; the game's own search stays empty.
        DUI.SafeCall(C_Container.SetItemSearch, "")
        ns.OpenClose.Take()
        if ns.Bank then ns.Bank.Build() end
        ns.Viewer.Build()
        ns.Saved.Start()
        for _, w in ipairs(ns.windows) do
            Window.Place(w)
            DUI.Win.Repaint(w)
            Window.Relayout(w)
        end
    end, "bags:build")
end

function ns.Refresh(mod)
    ns.module = mod
    if not ns.window then return end
    DUI.AfterCombat(function()
        for _, w in ipairs(ns.windows) do
            Window.Place(w)
            DUI.Win.Repaint(w)
            Window.PaintChips(w)
            Window.ApplyHeader(w)
            -- The search box's switch eases the tool row as the filters coming do.
            ns.Layout.easing = Window.SearchShown(w) ~= w.searchLaid
            -- A failure must not leave every later layout easing, nor stop the other windows.
            local laid = DUI.SafeCall(Window.Relayout, w)
            ns.Layout.easing = false
            if laid then Window.FillAll(w) end
        end
        if ns.Slots then ns.Slots.Apply() end
        if ns.Bank and ns.Bank.Refresh then ns.Bank.Refresh() end
        ns.Viewer.Sync()
    end, "bags:refresh")
end

-- Setup tour stop (Tour.lua). Opening the game's bags from here would run its
-- bag code tainted (see OpenClose.lua), so the player opens them (the card says
-- how) and the highlight glides onto the window once it's up.

local function bagsOpen() return ns.window ~= nil and ns.window:IsVisible() end

-- The player's own bag key (B unless rebound).
local function bagKey()
    if type(GetBindingKey) == "function" then
        local key = GetBindingKey("OPENALLBAGS")
        if type(key) == "string" and key ~= "" then
            return type(GetBindingText) == "function" and GetBindingText(key, true) or key
        end
    end
    return "B"
end

DUI.Tour.Add("bags", {
    order = 30,
    title = L["Bags in groups"],
    text = function()
        local pop = DUI.Tour.Pop
        if not bagsOpen() then
            return string.format(L["Your bags sort items into groups by kind. Press %s to open them."], pop(bagKey()))
        end
        -- Alts leaves the portrait's menu while the viewer is off, so the tour only
        -- names what's there.
        if not ns.Viewer.On() then
            return string.format(L["%s an item to move it to another group, lock it so it's never sold, or sell it as junk. %s the bag icon at the top to open your %s."],
                pop(L["Alt-right-click"]), pop(L["Right-click"]), pop(BANK or L["Bank"]))
        end
        return string.format(L["%s an item to move it to another group, lock it so it's never sold, or sell it as junk. %s the bag icon at the top to open your %s or your %s, from anywhere."],
            pop(L["Alt-right-click"]), pop(L["Right-click"]), pop(BANK or L["Bank"]), pop(L["Alts"]))
    end,
    available = function() return ns.module ~= nil and DUI:Get("Bags", "enabled") ~= false end,
    wait = true,
    part = function() return ns.window end,
})
