-- The options window. The rail on the left (Nav.lua), the current page on
-- the right: the header (the group's plaque, the page's title, a rule and the
-- X, then the description beside the page's controls), the optional live
-- sample (SampleStrip.lua), the page's tabs and its scrolling cards. Pages come
-- from the registry, so modules show up without window code here.

local _, DUI = ...
local Style, W, Options, Nav, Theme = DUI.Style, DUI.Widgets, DUI.Options, DUI.OptionsNav, DUI.OptionsTheme
local SIZE = DUI.Style.SIZE
local C = W.COLORS
local L = DUI.L
local T = Options.Text

local Panel = {}
DUI.OptionsPanel = Panel

Panel.SIZE = { 1000, 680 }   -- default window size
Panel.MIN = { 860, 560 }     -- minimum resize
Panel.CONTENT_LEFT, Panel.CONTENT_RIGHT = 22, 22   -- page margins
Panel.TOP = 16               -- space over the header
-- The header: a 34 px row (plaque, title, rule, X), 6 px, then a 24 px row
-- (description and the page's controls). HEADER - TOP is its height.
Panel.ROW1, Panel.ROW_GAP, Panel.ROW2 = 34, 6, 24
Panel.HEADER = Panel.TOP + Panel.ROW1 + Panel.ROW_GAP + Panel.ROW2
Panel.HEADER_GAP = 12        -- under the header
Panel.HEADER_SPACE = 14      -- between the plaque, the title, the rule and the X
Panel.CONTROL_GAP = 16       -- between the header's controls, and from the description
Panel.TITLE_SIZE = 26        -- the page's title
Panel.PLAQUE_H, Panel.PLAQUE_SLANT, Panel.PLAQUE_PAD = 26, 10, 22
Panel.CLOSE = 16
Panel.SWITCH_LABEL_GAP = 8   -- a header switch's label after it
Panel.SAMPLE_GAP = 12        -- gap between the live sample and the settings
Panel.TABS_GAP = 12          -- under the page's tabs
Panel.TAB_ROW_GAP = 4        -- between rows of tabs when they wrap
Panel.SCROLL_W, Panel.SCROLL_IN = 2, 6   -- the cards' scroll bar, in from the content's right edge
Panel.JUMP_MARGIN = 8        -- space kept above a setting we jump to
Panel.MIN_QUERY = 2          -- letters needed before search results show
Panel.SLIDE = 12             -- slide-in distance for search results and a tab's cards, px
Panel.RISE_STEPS = 3         -- cards that lift in one after another; the rest come with the last
Panel.REDRAW_EVERY = 0.05      -- longest a slider drag redraws the preview, seconds (20 a second)
-- Page area width. PatchNotesUI reads it; updated on resize.
Panel.CONTENT_WIDTH = Panel.SIZE[1] - 2 - Nav.RAIL_W - Panel.CONTENT_LEFT - Panel.CONTENT_RIGHT

local frame, nav, grip
local header, resetPage, testSwitch, designSwitch, sampleStrip, tabRow, results, scroll, scrollBar, emptyText
local undoButton, undoOn     -- undoOn: there is something to undo, so the button is there or fading in
-- A bleed page's scroll child: as wide as the whole content area, the page
-- inside it at the usual margin, so a piece of the page can reach past it.
local holder
local designPages = {}       -- page id -> true while in Design mode (session only)
local pageFrames = {}
local lastPage = {}          -- rail entry (group or plugin) -> last page shown in it
local current, query = nil, ""
local pageScroll = 0         -- scroll position when a search began
local scrollView = 0         -- the list's visible height, from the window's own size
-- Where the window was when unlocking hid it, so locking can restore it.
-- Panel.Show clears this.
local hiddenForUnlock, hiddenPage, hiddenScroll = false, nil, 0
local hiddenTab

local function trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end

-- The window's outline is always one pixel, whatever General's border width:
-- the rail and the page are measured from inside it.
Panel.OUTLINE = 1
local function border() return DUI.Pixel.Px(frame, Panel.OUTLINE) end

-- Page area width: window minus rail, border and margins.
local function contentWidth()
    if not frame then return Panel.CONTENT_WIDTH end
    local w = frame:GetWidth()
    if type(w) ~= "number" or w <= 0 then w = Panel.SIZE[1] end
    return math.floor(w - 2 * border() - Nav.RAIL_W - Panel.CONTENT_LEFT - Panel.CONTENT_RIGHT)
end
Panel.ContentWidth = contentWidth

-- ---------------------------------------------------------------------
-- Scrolling
-- ---------------------------------------------------------------------

local function scrollRange(sf)
    local child = sf:GetScrollChild()
    local h = child and child:GetHeight() or 0
    local view = sf:GetHeight()
    if type(h) ~= "number" or type(view) ~= "number" then return 0, 0 end
    return math.max(0, h - view), view
end

local function updateScrollBar()
    if scrollBar then scrollBar.Stop(); scrollBar.Update() end
end

-- ---------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------

Panel.DISCORD = "https://discord.gg/eeSYZDd6ar"
Panel.KOFI = "https://ko-fi.com/daylightui"
Panel.PATREON = "https://www.patreon.com/cw/DaylightUI"
Panel.PROFILES_SITE = "https://www.daylightui.com/profiles"
Panel.DONATORS = "donators"   -- page id (Donators.lua)

-- A box with the link selected to copy, since addons can't open a browser.
local function showLink(which, url, text)
    DUI.Widgets.Ask({ key = which, text = text, yes = CLOSE or L["Close"], no = false,
        input = { initial = url, locked = true } })
end

function Panel.ShowDiscord()
    showLink("DAYLIGHTUI_DISCORD", Panel.DISCORD,
        L["Join the DaylightUI Discord: press Ctrl+C to copy the link, then paste it in your browser."])
end

function Panel.ShowKofi()
    showLink("DAYLIGHTUI_KOFI", Panel.KOFI,
        L["Support DaylightUI on Ko-fi: press Ctrl+C to copy the link, then paste it in your browser."])
end

function Panel.ShowPatreon()
    showLink("DAYLIGHTUI_PATREON", Panel.PATREON,
        L["Become a Daylight UI VIP on Patreon: press Ctrl+C to copy the link, then paste it in your browser."])
end

function Panel.ShowProfilesSite()
    showLink("DAYLIGHTUI_PROFILES_SITE", Panel.PROFILES_SITE,
        L["Profiles shared by Daylight UI players: press Ctrl+C to copy the link, then paste it in your browser."])
end

-- An attention-grabbing button: lifted band, lit outline, gradient text and
-- a light sweep on show and hover. Used for the home page's support buttons
-- and the shared profiles card.
function Panel.SupportButton(parent, text, onClick, h, minW)
    local b = W.Button(parent, DUI.GradientText(text), h or 24)
    b.main = true
    b.Paint()
    b.SetActive(true)
    b.FitWidth(minW or 100)
    b.shine = b:CreateTexture(nil, "OVERLAY")
    b.shine:SetTexture(DUI.MEDIA .. "glow.png")
    b.shine:SetBlendMode("ADD")
    b.shine:SetHeight((h or 24) + 12)
    b.shine:Hide()
    local function shine()
        local M = DUI.Motion
        M.Sweep(b.shine, b, { width = 40, dur = M.SLOW + M.NORMAL, alpha = 0.55,
            color = { Style.SweepAt() } })
    end
    b:SetScript("OnClick", onClick)
    b:HookScript("OnShow", shine)
    b:HookScript("OnEnter", shine)
    return b
end

-- A header switch: the switch, then its label 8 px after it. tip(owner)
-- shows its tooltip.
local function headerSwitch(parent, label, spec, tip)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(Panel.ROW2)
    f:EnableMouse(true)
    W.toggle(f, nil, spec)
    f.control:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.label = W.Font(f, W.BODY, SIZE.body, Style.INK.TEXT)
    f.label:SetPoint("LEFT", f.control, "RIGHT", Panel.SWITCH_LABEL_GAP, 0)
    f.label:SetText(label)
    function f.Fit()
        local w = f.label:GetStringWidth()
        if type(w) ~= "number" or DUI.IsSecret(w) then w = 0 end
        f:SetWidth(W.SWITCH_W + Panel.SWITCH_LABEL_GAP + math.ceil(w))
    end
    f.Fit()
    for _, x in ipairs({ f, f.control }) do
        x:HookScript("OnEnter", function() tip(f) end)
        x:HookScript("OnLeave", W.HideTooltip)
    end
    f:Hide()
    return f
end

local function buildHeader()
    local Chrome, INK = DUI.InstallerChrome, Style.INK
    header = CreateFrame("Frame", nil, frame)
    header:SetHeight(Panel.HEADER - Panel.TOP)

    -- Row 1: the group's plaque, the page's title, a rule out to the X.
    header.plaque = Chrome.Plaque(header, Panel.PLAQUE_H, Panel.PLAQUE_SLANT, Panel.PLAQUE_PAD)
    Style.SetTextSize(header.plaque.text, Nav.CAPS)
    header.plaque:SetPoint("LEFT", header, "TOPLEFT", 0, -Panel.ROW1 / 2)
    header.title = W.Font(header, W.TITLE, Panel.TITLE_SIZE, INK.TITLE)
    header.title:SetPoint("LEFT", header.plaque, "RIGHT", Panel.HEADER_SPACE, 0)
    header.close = W.Close(header, function() DUI.Motion.Vanish(frame) end, Panel.CLOSE)
    header.close:SetPoint("RIGHT", header, "TOPRIGHT", 0, -Panel.ROW1 / 2)
    header.rule = Chrome.Rule(header, 1, false)
    header.rule:SetPoint("LEFT", header.title, "RIGHT", Panel.HEADER_SPACE, 0)
    header.rule:SetPoint("RIGHT", header.close, "LEFT", -Panel.HEADER_SPACE, 0)

    -- Row 2: the description, cut where it meets the page's controls; the
    -- full text on hover.
    local row2 = -(Panel.ROW1 + Panel.ROW_GAP)
    header.controls = CreateFrame("Frame", nil, header)
    header.controls:SetHeight(Panel.ROW2)
    header.controls:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, row2)
    header.desc = W.Font(header, W.BODY, SIZE.small, INK.LABEL)
    header.desc:SetMaxLines(1)
    header.desc:SetWordWrap(false)
    header.desc:SetPoint("LEFT", header, "TOPLEFT", 0, row2 - Panel.ROW2 / 2)
    header.desc:SetPoint("RIGHT", header.controls, "LEFT", -Panel.CONTROL_GAP, 0)
    header.descHit = CreateFrame("Frame", nil, header)
    header.descHit:SetAllPoints(header.desc)
    header.descHit:EnableMouse(true)
    header.descHit:SetScript("OnEnter", function(self)
        local page = Options.GetPage(current)
        if page and page.desc then W.Tooltip(self, T(Options.PageLabel(page.id)), T(page.desc)) end
    end)
    header.descHit:SetScript("OnLeave", W.HideTooltip)

    -- Home page support buttons (Patreon, Ko-fi, donators page), on a row of
    -- their own under the description, placed by placeHeaderButtons.
    local function supportButton(text, onClick)
        return Panel.SupportButton(header, text, onClick)
    end
    header.donators = supportButton(L["Top Donators"], function() Panel.Show(Panel.DONATORS) end)
    header.tip = supportButton(L["Tip Daylight"], function() Panel.ShowKofi() end)
    header.vip = supportButton(L["Be a VIP supporter"], function() Panel.ShowPatreon() end)

    resetPage = W.Button(header.controls, L["Reset page"], Panel.ROW2)
    resetPage.fit = 96
    W.Confirm(resetPage, L["Reset page"], function()
        local page = Options.GetPage(current)
        if page then Options.ResetPage(page) end
        W.Redraw(nil, page)   -- rows with their own set fire no SettingChanged
    end)
    resetPage:HookScript("OnEnter", function()
        W.Tooltip(resetPage, L["Reset page"], L["Puts every setting on this page back to its default."])
    end)
    resetPage:HookScript("OnLeave", W.HideTooltip)

    -- Left of the others, so it comes and goes without moving them.
    undoButton = W.Button(header.controls, L["Undo"], Panel.ROW2)
    undoButton:Hide()
    undoButton:SetScript("OnClick", function() Panel.Undo() end)
    undoButton:HookScript("OnEnter", function() Panel.UndoTip() end)
    undoButton:HookScript("OnLeave", W.HideTooltip)

    -- "Test frame" switch for pages with preview parts. Shows a test sample
    -- of just that frame (DUI.SetTestSolo).
    testSwitch = headerSwitch(header.controls, L["Test frame"], {
        get = function() return DUI.testSolo ~= nil end,
        set = function(on)
            local page = Options.GetPage(current)
            DUI.SetTestSolo(on and page and page.preview or nil)
            Panel.Refresh()   -- reflect it if combat blocked the change
        end,
    }, function(owner)
        W.Tooltip(owner, L["Test frame"], L["Shows a sample of just this frame while you edit it, and every change "
            .. "as you make it. Stays on across pages until you switch it off; combat ends it."])
    end)

    -- Design mode, for pages whose preview has movable pieces. The preview
    -- grows into a bigger stage. Remembered per page.
    designSwitch = headerSwitch(header.controls, L["Design mode"], {
        get = function() return designPages[current] == true end,
        set = function(on) Panel.SetDesign(on) end,
    }, function(owner)
        W.Tooltip(owner, L["Design mode"], L["Drag the pieces of the preview to move them: each stays where you let go, "
            .. "or catches on a dot right beside it. Click one, and the arrow keys nudge it (Shift for bigger steps). "
            .. "Every move changes the same settings as the cards below."])
    end)
end

-- Saves a Design mode drag (Strip.New's onMove) the same way a card would.
local function saveMove(changes)
    local page = Options.GetPage(current)
    if not page then return end
    Options.Undo.Run(page, nil, "move", function()
        for _, c in ipairs(changes) do
            if c[1] ~= nil and c[2] ~= nil and not Options.Locked(page, { key = c[1] }) then
                DUI:Set(page.scope, Options.Key(page, c[1]), c[2])
            end
        end
    end)
end

local function buildScroll()
    -- Live sample between the header and the settings.
    sampleStrip = DUI.SampleStrip.New(frame, function(keys) Panel.JumpTo(keys) end, saveMove, function(keys)
        designPages[current] = nil
        Panel.JumpTo(keys)
    end)
    -- Arrow key nudges start from the current setting value.
    sampleStrip.onRead = function(key)
        local page = Options.GetPage(current)
        return page and DUI:Get(page.scope, Options.Key(page, key))
    end
    -- Zoom changes the preview height, so the page has to relayout.
    sampleStrip.onZoom = function() Panel.Refresh() end
    -- The added piece is selected, so Design mode's filter shows its card.
    sampleStrip.onAdded = function() Panel.Refresh() end
    -- While a grip is dragged, write straight into the saved table with no
    -- SettingChanged, or the real frames would relayout on every step.
    -- saveMove sends the final value on release.
    sampleStrip.onPreview = function(key, value)
        local page = Options.GetPage(current)
        local mod = page and DUI:GetModule(page.scope)
        if mod and type(mod.db) == "table" then
            Options.Undo.Quiet(page.scope, Options.Key(page, key))
            DUI.DB.SetPath(mod.db, Options.Key(page, key), value)
        end
    end
    -- A drag fires many times a frame on a fast machine and each redraw lays the whole sample out
    -- again, so redraw at most REDRAW_EVERY seconds apart: the first at once, the rest as one
    -- trailing redraw, so the preview always ends on the last value.
    local lastDraw, queued = -1, false
    local function redrawNow()
        lastDraw, queued = GetTime(), false
        if sampleStrip:IsShown() and sampleStrip.lastWidth then
            sampleStrip.Redraw(sampleStrip.lastWidth, sampleStrip.lastRoom)
        end
    end
    local function redrawSoon()
        local wait = Panel.REDRAW_EVERY - (GetTime() - lastDraw)
        if wait <= 0 or not C_Timer then return redrawNow() end
        if queued then return end
        queued = true
        C_Timer.After(wait, redrawNow)
    end
    -- Same quiet write for a slider being dragged on a page with a preview.
    -- The slider saves for real on release (Options.Preview).
    Options.previewer = function(page, item, value)
        local mod = DUI:GetModule(page.scope)
        local into = page.scope == "general" and DUI.DB.General() or (mod and mod.db)
        if query ~= "" or page ~= Options.GetPage(current) or not sampleStrip:IsShown()
            or not sampleStrip.lastWidth or type(into) ~= "table" then
            return false
        end
        Options.Undo.Quiet(page.scope, Options.Key(page, item.key))
        DUI.DB.SetPath(into, Options.Key(page, item.key), value)
        redrawSoon()
        return true
    end
    -- A long page's tabs, wrapping onto more rows when the window is narrow.
    tabRow = CreateFrame("Frame", nil, frame)
    tabRow:SetHeight(W.SLANT_TAB_H)
    tabRow.buttons = {}
    tabRow:Hide()

    scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetScript("OnSizeChanged", updateScrollBar)
    scrollBar = W.Scroll(scroll, { x = Panel.CONTENT_RIGHT - Panel.SCROLL_IN - Panel.SCROLL_W, width = Panel.SCROLL_W,
        track = false, onWheel = function() W.CloseMenu() end })
    scrollBar:HookScript("OnMouseDown", function() W.CloseMenu() end)
    holder = CreateFrame("Frame", nil, scroll)
    holder:SetSize(1, 1)
    holder:Hide()

    -- Search results (Results.lua).
    results = DUI.OptionsResults.New(scroll, function(pageId, keys) Panel.OpenResult(pageId, keys) end)
    results:Hide()
    -- A page's heading showed all its rows: the list is longer now.
    results.onChange = function()
        updateScrollBar()
        Panel.PadChanged()
    end

    emptyText = W.Font(frame, W.BODY, SIZE.body, C.dim, "CENTER")
    emptyText:SetPoint("TOP", scroll, "TOP", 0, -60)
    emptyText:Hide()
end

-- Window scale (Ctrl + mouse wheel), saved along with its size.
Panel.SCALE_MIN, Panel.SCALE_MAX = 0.7, 1.3
function Panel.Scale()
    local s = DUI.DB.Root().optionsWindow
    local v = type(s) == "table" and tonumber(s.scale) or 1
    return math.max(Panel.SCALE_MIN, math.min(Panel.SCALE_MAX, v))
end

-- Screen size in the window's own units, since it may be scaled.
local function screen()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(sw) ~= "number" or sw <= 0 then sw = 1920 end
    if type(sh) ~= "number" or sh <= 0 then sh = 1080 end
    local k = Panel.Scale()
    return sw / k, sh / k
end

-- Saved window size, clamped to the screen.
local function clamp(w, h)
    local sw, sh = screen()
    w = math.max(Panel.MIN[1], math.min(sw, tonumber(w) or Panel.SIZE[1]))
    h = math.max(Panel.MIN[2], math.min(sh, tonumber(h) or Panel.SIZE[2]))
    return math.floor(w + 0.5), math.floor(h + 0.5)
end

local function savedSize()
    local s = DUI.DB.Root().optionsWindow
    if type(s) == "table" then return clamp(s.w, s.h) end
    return clamp(Panel.SIZE[1], Panel.SIZE[2])
end

local layoutContent, fillTabs, fitTabs

-- The rail's height inside the window's border.
local function railHeight()
    local h = frame:GetHeight()
    if type(h) ~= "number" or h <= 0 then h = Panel.SIZE[2] end
    return h - 2 * border()
end

-- Corner resize grip (Win.Grip). Size is the start size plus mouse travel,
-- not StartSizing, which could jump to a huge size at the start. Clamped to
-- the screen with the top-left pinned. Panel.Resize saves it on release.
local function buildGrip()
    grip = DUI.Win.Grip(frame, { min = Panel.MIN, place = function() end,
        set = function(w, h) Panel.Resize(w, h) end })
end

local function build()
    frame = CreateFrame("Frame", "DaylightUIOptions", UIParent)
    -- Start hidden. A new frame is shown by default, so the first open
    -- would never fire OnShow and the fade-in would be skipped.
    frame:Hide()
    frame:SetScale(Panel.Scale())
    frame:SetSize(savedSize())
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    -- When the row the D-pad was on goes away (a setting that redraws its page,
    -- a search, another tab), it goes to the first row shown, or to the page in
    -- the list when none shows (Design mode before a piece is picked), instead
    -- of the window's top left, the page list, whose first entry would show Home.
    frame.padFallback = function() return Panel.FirstStop() or Panel.RailRow(current) end
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnHide", function()
        W.CloseMenu()
        W.HideTooltip()
        DUI.Win.KeysOn(frame, false)
        -- A color or slider let go by the closing itself still counts.
        C_Timer.After(0, function() if not frame:IsShown() then Options.Undo.Close() end end)
    end)
    -- Ctrl + Z undoes, unless the player has it bound to something. Ctrl + F goes
    -- to the search: Home's own line when Home is on show, else the box at the top
    -- of the rail. Other keys pass on to the game.
    DUI.Win.Keys(frame, function(key)
        if key == "Z" and Panel.UndoKeyFree() and IsControlKeyDown() and not IsShiftKeyDown() and not IsAltKeyDown() then
            return Panel.Undo()
        end
        if key ~= "F" or not IsControlKeyDown() then return false end
        local home = DUI.OptionsHome
        if home and home.Focus and home.Focus() == true then return true end
        if nav and nav.searchBox then
            nav.searchBox:SetFocus()
            nav.searchBox:HighlightText()
            return true
        end
        return false
    end)
    frame:HookScript("OnShow", function()
        DUI.Win.KeysOn(frame, true)
        Options.Undo.Open()
    end)
    Style.Shell(frame, { bgAlpha = 0.97, borderPx = Panel.OUTLINE })
    frame.bg = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    DUI.Palette.Paint(frame.bg, "SetColorTexture", C.stage, 0.97)
    -- Fade only, no lift: moving a window this full costs fps.
    -- Escape closes it through the motion kit's stand-in so it still fades.
    DUI.Motion.Window(frame)
    nav = Nav.New(frame, {
        Group = function(key) Panel.ShowGroup(key) end,
        Page = function(id) Panel.Show(id) end,
        Module = function(name, on)
            Options.SetModule(name, on, function() DUI.Fire("OptionsChanged") end)
        end,
        Search = function(text) Panel.Typed(text) end,
        Unlock = function()
            if DUI.Movers.unlocked then DUI.Movers.Lock() else DUI.Movers.Unlock() end
        end,
        Discord = function() Panel.ShowDiscord() end,
        Bug = function()
            Panel.Toggle()
            if DUI.BugReport then DUI.BugReport.Show() end
        end,
    })
    buildHeader()
    buildScroll()
    buildGrip()
    -- Ctrl + mouse wheel scales it, like our other windows.
    DUI.Win.WheelScale(frame, Panel.Scale, function(v) Panel.SetScale(v) end, Panel.SCALE_MIN, Panel.SCALE_MAX)
    Panel.PadKeys()
    -- Reflow the page and the rail live while the corner is dragged.
    frame:SetScript("OnSizeChanged", function()
        if current then
            nav.SetHeight(railHeight())
            layoutContent()
        end
    end)
end

local function bleeding()
    local page = current and query == "" and Options.GetPage(current)
    return page and page.bleed == true or false
end

-- A bleed page's height without the gap a page leaves under its last card, so
-- a scene as tall as the view has nothing to scroll.
local function bleedHeight(pf)
    local h = pf:GetHeight()
    if type(h) ~= "number" then return 1 end
    return math.max(1, h - W.CARD_GAP)
end

-- The page scrolls in its holder on a bleed page, by itself on any other.
local function seat(pf)
    if bleeding() then
        if not pf.holderHooked then
            -- The holder follows the page's height, so the page still scrolls to its end.
            pf.holderHooked = true
            pf:HookScript("OnSizeChanged", function()
                if holder:IsShown() and pf:GetParent() == holder then holder:SetHeight(bleedHeight(pf)) end
            end)
        end
        if pf:GetParent() ~= holder then pf:SetParent(holder) end
        pf:ClearAllPoints()
        pf:SetPoint("TOPLEFT", holder, "TOPLEFT", Panel.CONTENT_LEFT, 0)
        holder:SetHeight(bleedHeight(pf))
        holder:Show()
        if scroll:GetScrollChild() ~= holder then scroll:SetScrollChild(holder) end
    else
        holder:Hide()
        if pf:GetParent() ~= scroll then pf:SetParent(scroll) end
        if scroll:GetScrollChild() ~= pf then scroll:SetScrollChild(pf) end
    end
end

-- Stacks header, live sample (if any), tabs and scroll area down the page area.
-- A bleed page has none of them: its scroll area fills the content area.
local function layoutBleed()
    local T = border()
    local cw = contentWidth()
    Panel.CONTENT_WIDTH = cw
    header:Hide()
    sampleStrip:Hide()
    tabRow:Hide()
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", T + Nav.RAIL_W, -T)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -T, T)
    local fh = frame:GetHeight()
    scrollView = type(fh) == "number" and math.max(0, fh - 2 * T) or 0
    local fw = frame:GetWidth()
    if type(fw) ~= "number" or fw <= 0 then fw = Panel.SIZE[1] end
    holder:SetWidth(fw - 2 * T - Nav.RAIL_W)
    local pf = pageFrames[current]
    if pf then
        if pf:GetWidth() ~= cw then
            pf:SetWidth(cw)
            pf.Layout(query)
        end
        seat(pf)
    end
    scrollBar:ClearAllPoints()
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", -(Panel.SCROLL_IN + Panel.SCROLL_W), 0)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", -(Panel.SCROLL_IN + Panel.SCROLL_W), 0)
    updateScrollBar()
end

function layoutContent()
    if bleeding() then return layoutBleed() end
    header:Show()
    if query ~= "" then holder:Hide() end
    local barX = Panel.CONTENT_RIGHT - Panel.SCROLL_IN - Panel.SCROLL_W
    scrollBar:ClearAllPoints()
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", barX, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", barX, 0)
    local T = border()
    local left = T + Nav.RAIL_W + Panel.CONTENT_LEFT
    local cw = contentWidth()
    Panel.CONTENT_WIDTH = cw
    local top = T + Panel.TOP
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(T + Panel.CONTENT_RIGHT), -top)
    header:SetWidth(cw)
    local tall = Panel.HEADER - Panel.TOP + Panel.HeaderExtra()
    top = top + tall
    header:SetHeight(tall)
    top = top + Panel.HEADER_GAP
    sampleStrip:ClearAllPoints()
    sampleStrip:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
    sampleStrip:SetWidth(cw)
    if sampleStrip:IsShown() then top = top + sampleStrip:GetHeight() + Panel.SAMPLE_GAP end
    if tabRow:IsShown() then
        tabRow:ClearAllPoints()
        tabRow:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
        local h = fitTabs(cw)
        top = top + h + Panel.TABS_GAP
    end
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(T + Panel.CONTENT_RIGHT), T)
    local fh = frame:GetHeight()
    scrollView = type(fh) == "number" and math.max(0, fh - top - T) or 0
    local pf = pageFrames[current]
    if pf and pf:GetWidth() ~= cw then
        pf:SetWidth(cw)
        pf.Layout(query)
    end
    if pf and query == "" and pf:IsShown() then seat(pf) end
    updateScrollBar()
end

-- Places the rail inside the border, whatever its thickness, and lights the
-- window's outline in the Daylight gradient.
local function layoutFrame()
    local T = border()
    nav.rail:ClearAllPoints()
    nav.rail:SetPoint("TOPLEFT", frame, "TOPLEFT", T, -T)
    nav.rail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", T, T)
    nav.SetHeight(railHeight())
    frame.bg:ClearAllPoints()
    frame.bg:SetPoint("TOPLEFT", frame, "TOPLEFT", T, -T)
    frame.bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -T, T)
    local s = Style.GetShell(frame)
    if s then
        local a, z = Style.GRADIENT_SHAPE[1], Style.GRADIENT_SHAPE[2]
        Style.SetShellColors(s, z, nil, { a, z })
    end
end

-- State for the rail: the page on show, and while searching the matches per
-- page. hits is the same Options.Search the results use.
local function navState(hits)
    local state = { page = current }
    if query ~= "" then
        state.pageCounts = {}
        for _, hit in ipairs(hits or Options.Search(query)) do
            state.pageCounts[hit.page.id] = (state.pageCounts[hit.page.id] or 0) + 1
        end
    end
    return state
end

-- Support buttons only show on the home page, on a row of their own.
local function placeDonators(on)
    -- A bleed page (Home) carries them on its own slab.
    on = on and not bleeding()
    header.supportOn = on
    header.donators:SetShown(on)
    header.tip:SetShown(on)
    header.vip:SetShown(on)
end

-- animate: a page change in an open window. The group's word, the page's
-- name and its description each lift through the last ones, and the plaque's
-- width glides to its new word.
local function fillHeader(page, animate)
    placeDonators(page.id == "home")
    header.plaque.Set(DUI.InstallerChrome.Spaced(T(Nav.LabelOf(page.id))), animate)
    DUI.Motion.Swap(header.title, T(Options.PageLabel(page.id) or page.label))
    if animate then DUI.Motion.Swap(header.desc, T(page.desc or "")) else header.desc:SetText(T(page.desc or "")) end
end

-- Fades the header's words in where there were none to swap (search, or a
-- page after Home).
local function fadeInWords()
    local M = DUI.Motion
    M.Fade(header.plaque.text, 0, 1, M.NORMAL)
    M.Fade(header.title, 0, 1, M.NORMAL)
    M.Fade(header.desc, 0, 1, M.NORMAL)
end

-- Fades in the support buttons and sample with an incoming page or results;
-- the old ones go at once. A page's header words swap themselves (fillHeader).
local function fadeInExtras()
    local M = DUI.Motion
    if header.donators:IsShown() then M.Fade(header.donators, 0, 1, M.NORMAL) end
    if header.tip:IsShown() then M.Fade(header.tip, 0, 1, M.NORMAL) end
    if header.vip:IsShown() then M.Fade(header.vip, 0, 1, M.NORMAL) end
    -- Stepped by hand: under an alpha animation, a piece of the sample fading in
    -- on its own (a nameplate's faction crest) was left fully clear in game.
    if sampleStrip:IsShown() then M.FadeIn(sampleStrip) end
end

-- The page's cards in view lift in one after another, at most RISE_STEPS
-- apart. dx: from that side (a tab's cards), else up from a little low.
-- only: just the cards of these groups ({ [group] = true }).
-- Started next frame: the frame that opened the page also built it, and that
-- long frame's time would otherwise end the motion in its first step.
local function cardsIn(pf, dx, only)
    if not DUI.Motion.On() then return end
    local list = {}
    for _, c in ipairs(pf.cards) do
        if c:IsShown() and (only == nil or only[c.group]) then
            list[#list + 1] = c
            c:SetAlpha(0)
        end
    end
    pf.riseToken = (pf.riseToken or 0) + 1
    local token = pf.riseToken
    C_Timer.After(0, function()
        local Feel, M = DUI.Win.Feel, DUI.Motion
        local go = token == pf.riseToken and pf:IsVisible() and M.On()
        for i, c in ipairs(list) do
            if not go then
                -- A newer change took over, or the page went: never left clear.
                c:SetAlpha(1)
            else
                local delay = math.min(i - 1, Panel.RISE_STEPS - 1) * Feel.STEP
                Feel.Piece(c, delay, M.FAST, dx and 0 or nil)
                if dx then Feel.Glide(c, dx, 0, M.FAST, delay) end
            end
        end
    end)
end

-- The empty-results line fades in once; further typing leaves it alone.
local function showEmpty(on)
    local fresh = on and not emptyText:IsShown()
    emptyText:SetShown(on)
    if fresh then DUI.Motion.Fade(emptyText, 0, 1, DUI.Motion.FAST) end
end

-- A search shows its results, or is typed and about to (Panel.Typed).
local function searching()
    return query ~= "" or (nav ~= nil and (nav.searchBox:GetText() or "") ~= "")
end

-- Empties the search box, which ends the search (Panel.Search).
local function clearSearch()
    if nav and (nav.searchBox:GetText() or "") ~= "" then nav.searchBox:SetText("") end
    Panel.Search("")
end

-- Ends the search without restoring the old page, because Panel.Show is
-- about to open another one.
local function dropSearch()
    query = ""
    results:Hide()
    -- The box's onChange calls Panel.Search(""), which does the rest.
    if nav and (nav.searchBox:GetText() or "") ~= "" then nav.searchBox:SetText("") end
end

-- The home page's support buttons have a row of their own under the
-- description, from the left edge, so they never crowd the title whatever the
-- window's width; the header grows to hold it.
Panel.SUPPORT_ROW_GAP = 6   -- between the description's row and the support buttons' row
Panel.SUPPORT_H = 24

-- How much taller the header is while it holds the support buttons' row.
function Panel.HeaderExtra()
    if not (header and header.supportOn) or bleeding() then return 0 end
    return Panel.SUPPORT_ROW_GAP + Panel.SUPPORT_H
end

-- The page's controls on the description's row, right-aligned, left to right:
-- Undo while there is something to undo, Reset page, Test frame, Design mode.
function Panel.HeaderControls()
    local out = {}
    if undoOn then out[1] = undoButton end
    for _, c in ipairs({ resetPage, testSwitch, designSwitch }) do
        if c:IsShown() then out[#out + 1] = c end
    end
    return out
end

local function placeHeaderButtons()
    local x = 0
    local list = Panel.HeaderControls()
    for i = #list, 1, -1 do
        local c = list[i]
        if c.Fit then c.Fit() end
        c:ClearAllPoints()
        c:SetPoint("RIGHT", header.controls, "RIGHT", -x, 0)
        x = x + c:GetWidth() + (i > 1 and Panel.CONTROL_GAP or 0)
    end
    header.controls:SetWidth(math.max(1, x))
    header.vip:ClearAllPoints()
    header.vip:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -(Panel.HEADER - Panel.TOP + Panel.SUPPORT_ROW_GAP))
    header.tip:ClearAllPoints()
    header.tip:SetPoint("LEFT", header.vip, "RIGHT", 10, 0)
    header.donators:ClearAllPoints()
    header.donators:SetPoint("LEFT", header.tip, "RIGHT", 10, 0)
    -- The header's height follows the row coming or going, so the page below moves too.
    local on = header.supportOn == true
    if header.laidSupport ~= on then
        header.laidSupport = on
        if current then layoutContent() end
    end
end
Panel.PlaceHeaderButtons = placeHeaderButtons

-- ---------------------------------------------------------------------
-- Undo (Options.Undo keeps the list)
-- ---------------------------------------------------------------------

-- Shows the button while there is something to undo. It fades either way, and
-- the controls right of it stay where they are.
local function syncUndo()
    if not undoButton then return end
    local step = Options.Undo.Peek()
    local on = step ~= nil
    if on == (undoOn == true) then
        if on and undoButton:IsMouseOver() and undoButton:IsVisible() then Panel.UndoTip() end
        return
    end
    undoOn = on
    if on then undoButton.FitWidth(64) else undoButton.Hover(false) end
    placeHeaderButtons()
    W.EaseShown(undoButton, on)
    if not on and undoButton:IsMouseOver() then W.HideTooltip() end
end
Options.Undo.onChange = function() if Panel.IsShown() then syncUndo() end end

-- Ctrl + Z is only taken while the player has nothing on it.
function Panel.UndoKeyFree()
    if type(GetBindingAction) ~= "function" then return false end
    local bound = GetBindingAction("CTRL-Z", true)
    return bound == nil or bound == ""
end

-- The card a row is on.
local function groupOf(page, item)
    for _, group in ipairs(page.groups or {}) do
        for _, it in ipairs(group.items or {}) do
            if it == item then return group end
        end
    end
end

function Panel.UndoTip()
    local step = Options.Undo.Peek()
    if not step or not undoOn then return W.HideTooltip() end
    local page = step.shows or step.page
    local where = Options.Path({ page = page, item = step.row, group = step.row and groupOf(page, step.row) })
    if Panel.UndoKeyFree() then where = where .. "\n\n" .. L["Ctrl+Z does the same."] end
    W.Tooltip(undoButton, string.format(L["Undo: %s"], Options.Undo.Label(step)), where)
end

-- The rows on show for these items, wherever they are: the results of a
-- search, or the page. Only the ones in view when inView is set.
local function rowsShowing(items, inView)
    local out = {}
    local function seen(row)
        if row.leaving or not row:IsVisible() then return false end
        if not inView then return true end
        local top, bottom, above, below = row:GetTop(), row:GetBottom(), scroll:GetTop(), scroll:GetBottom()
        if type(top) ~= "number" or type(bottom) ~= "number" or type(above) ~= "number" or type(below) ~= "number" then return false end
        return top <= above + 1 and bottom >= below - 1
    end
    local function look(row) if items[row.item] and seen(row) then out[#out + 1] = row end end
    if query ~= "" then
        for _, row in ipairs(results.shown or {}) do look(row) end
    else
        for _, card in ipairs(pageFrames[current].cards) do
            for _, row in ipairs(card.rows) do look(row) end
        end
    end
    return out
end

-- Undoing always shows what it changed: the row lights up where it is, or its
-- page opens at it as from a search.
local function showUndone(step)
    local page = step.shows or step.page
    page = page and Options.GetPage(page.id)
    local path = step.changes[1] and step.changes[1].path
    if page and page.reveal and path then page.reveal(path) end
    Panel.Refresh()
    if not page then return end
    local items = {}
    if step.row then
        items[step.row] = true
    else
        for _, c in ipairs(step.changes) do
            local hit = Options.FindRow(c.scope, c.path)
            if hit then items[hit.item] = true end
        end
        for _, r in ipairs(step.rows) do items[r.item] = true end
    end
    local rows = rowsShowing(items, step.row ~= nil)
    if #rows > 0 and (step.row or (page.id == current and query == "")) then return W.Flash(rows) end
    if page.id ~= current or searching() then
        Panel.Show(page.id)
    elseif designPages[current] then
        return   -- the preview just showed it, and only the picked piece's cards are out
    end
    local item = step.row
    if item and type(item.key) == "string" then return Panel.JumpTo({ item.key }) end
    -- A row with a set of its own has no name to jump to: its card's tab, then
    -- the row itself.
    local pf = pageFrames[current]
    if item and pf.tabs then
        local tab, at = nil, groupOf(page, item)
        for _, group in ipairs(page.groups) do
            tab = group.tab or tab
            if group == at then break end
        end
        tab = tab or pf.tabs[1]
        if tab ~= pf.tab then
            pf.SetTab(tab)
            Panel.Refresh()
        end
    end
    rows = rowsShowing(items, false)
    if item and rows[1] then
        local row = rows[1]
        local y = (row:GetParent().offsetY or 0) + (row.offsetY or 0)
        scroll:SetVerticalScroll(math.min(scrollRange(scroll), math.max(0, y - Panel.JUMP_MARGIN)))
        updateScrollBar()
    end
    W.Flash(rows)
end

-- Takes back the last change. True when there was one.
function Panel.Undo()
    if not Panel.IsShown() then return false end
    local step = Options.Undo.Back()
    if not step then
        syncUndo()
        return false
    end
    W.CloseMenu()
    showUndone(step)
    syncUndo()
    return true
end

-- ---------------------------------------------------------------------
-- Pages
-- ---------------------------------------------------------------------

-- Shows search results in place of the page. hits = Options.Search(query).
local function refreshResults(hits)
    local n = results.Fill(query, contentWidth(), Options.GetPage(current), hits)
    header.title:SetText(SEARCH or L["Search"])
    placeDonators(false)
    header.desc:SetText(n == 1 and L["1 setting matches."] or string.format(L["%d settings match."], n))
    emptyText:SetText(string.format(L["No settings match \"%s\"."], query))
    showEmpty(n == 0)
    -- Undo stays: a result's setting can be changed right there.
    resetPage:Hide()
    testSwitch:Hide()
    designSwitch:Hide()
    tabRow:Hide()
    placeHeaderButtons()
end

-- Builds the tab row for a page and marks the current tab.
function fillTabs(pf, live)
    for i, name in ipairs(live) do
        local b = tabRow.buttons[i]
        if not b then
            b = W.SlantTab(tabRow, "")
            b:SetScript("OnClick", function(self) Panel.SetTab(self.tab) end)
            tabRow.buttons[i] = b
        end
        b.tab = name
        b.text:SetText(T(name))
        b.FitWidth()
        b.Pick(pf.tab == name, b:IsVisible())
        b:Show()
    end
    for i = #live + 1, #tabRow.buttons do tabRow.buttons[i]:Hide() end
    tabRow.count = #live
end

-- Lays the tabs out across width, wrapping, and returns the row's height.
function fitTabs(width)
    local x, y = 0, 0
    for i = 1, tabRow.count or 0 do
        local b = tabRow.buttons[i]
        local w = b:GetWidth()
        if x > 0 and x + w > width then x, y = 0, y + W.SLANT_TAB_H + Panel.TAB_ROW_GAP end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", tabRow, "TOPLEFT", x, -y)
        x = x + w + W.SLANT_TAB_GAP
    end
    local h = y + W.SLANT_TAB_H
    tabRow:SetSize(width, h)
    return h
end

-- Re-reads every setting on the page (or the results) and updates the
-- surrounding chrome.
function Panel.Refresh()
    if not frame then return end
    local page = Options.GetPage(current)
    local pf = page and pageFrames[current]
    if not pf then return end
    nav.unlock.text:SetText(DUI.Movers.unlocked and L["Lock frames"] or L["Unlock frames"])
    nav.unlock.SetActive(DUI.Movers.unlocked == true)
    nav.SyncSetup()
    -- One search per keystroke serves both the counts and the results.
    local hits = query ~= "" and Options.Search(query) or nil
    nav.Layout(navState(hits))
    if query ~= "" then
        refreshResults(hits)
        layoutContent()
        return
    end
    pf.Refresh()
    pf.Layout("")
    emptyText:Hide()
    resetPage:SetShown(Options.HasValues(page))
    testSwitch:SetShown(page.preview ~= nil)
    testSwitch.control.Refresh()
    -- Only tabs with something to show right now.
    local live = {}
    if pf.tabs then
        for _, name in ipairs(pf.tabs) do
            if pf.TabHas(name) then live[#live + 1] = name end
        end
        local on = false
        for _, name in ipairs(live) do on = on or name == pf.tab end
        if not on and live[1] then
            pf.SetTab(live[1])
            pf.Layout("")
        end
    end
    local tabbed = #live >= 2
    if tabbed then fillTabs(pf, live) end
    tabRow:SetShown(tabbed)
    local design = designPages[current] == true
    sampleStrip.SetDesign(design)
    sampleStrip.Redraw(contentWidth(), DUI.SampleStrip.Room(frame:GetHeight(), design))
    designSwitch:SetShown(sampleStrip:IsShown() and sampleStrip.Movable())
    designSwitch.control.Refresh()
    placeHeaderButtons()
    -- Design mode shows only the selected piece's cards, none until one is picked.
    local filter
    if design and designSwitch:IsShown() then
        filter = {}
        local part = sampleStrip.SelectedPart()
        for _, key in ipairs(part and part.keys or {}) do
            local card = pf.Find(key)
            if card then
                filter[card] = true
                if card.group.reveal then card.group.reveal(key) end
            end
        end
        tabRow:Hide()
        emptyText:SetText(DUI.SampleStrip.DESIGN_EMPTY)
        showEmpty(part == nil)
    end
    local was = pf.filter
    pf.SetFilter(filter)
    if filter or was then pf.Layout("") end
    layoutContent()
    Panel.PadKeep()
end

-- A setting that hides rows (a card's own switch off, a choice that has no
-- more settings under it) can hide the very row the D-pad is on. It moves to
-- the card's title line, else the page's first stop, rather than staying on
-- a row fading away.
function Panel.PadKeep()
    if not (frame and frame:IsShown()) or InCombatLockdown() or not DUI.Pad.On() then return end
    local sn = _G.SmartNavigation
    local cur = type(sn) == "table" and sn.GetCurrentButton and sn:GetCurrentButton()
    if type(cur) ~= "table" or not (cur.leaving or not cur:IsVisible()) then return end
    local up = cur:GetParent()
    while up and up ~= frame do
        local head = up.head
        if type(head) == "table" and head.padRow and head:IsVisible() then return DUI.Pad.Settle(head) end
        up = up:GetParent()
    end
    if up == frame then DUI.Pad.Settle(Panel.FirstStop()) end
end

-- Gamepad support, modeled on the game's Settings window. Each row is a stop
-- (W.PadRow). A activates, Y resets to default, X picks a color pair's light
-- end, LB/RB switch tabs or pages, and the right stick scrolls.
-- This finds the page's first stop, where A from the page list lands.
function Panel.FirstStop()
    -- While searching, the results stand in for the page: their first row
    -- (the first block sits top left).
    if results and results:IsVisible() then
        for _, row in ipairs(results.shown or {}) do
            if row.padRow and row:IsVisible() then return row end
        end
        return nil
    end
    local pf = pageFrames[current]
    if not pf or not pf:IsVisible() then return nil end
    -- Cards are laid out top first, so take the first stop in view.
    local first = Panel.PadRows()[1]
    if first then return first end
    -- Custom pages (Home, Profiles list) use their top-left button.
    local best, bestTop, bestLeft
    local function consider(f)
        if not f:IsVisible() then return end
        local top, left = f:GetTop(), f:GetLeft()
        if type(top) ~= "number" or type(left) ~= "number" then return end
        if not best or top > bestTop + 1 or (math.abs(top - bestTop) <= 1 and left < bestLeft) then
            best, bestTop, bestLeft = f, top, left
        end
    end
    local function walk(f)
        if f.padRow then return not f.leaving and consider(f) or nil end
        if f:IsObjectType("Button") and f:IsEnabled() and f:IsMouseEnabled() then return consider(f) end
        for _, child in ipairs({ f:GetChildren() }) do walk(child) end
    end
    walk(pf)
    return best
end

function Panel.PadEnter()
    DUI.Pad.Settle(Panel.FirstStop())
end

-- The rows of the page in view that the D-pad stops on.
function Panel.PadRows()
    local out = {}
    local pf = pageFrames[current]
    if not pf or not pf:IsVisible() then return out end
    for _, card in ipairs(pf.cards or {}) do
        -- A card's own switch is a stop on its title line, before its rows.
        local head = card.head
        if head and head.padRow and head:IsVisible() and card.switch:IsShown() then out[#out + 1] = head end
        for _, row in ipairs(card.rows or {}) do
            if row.padRow and not row.leaving and row:IsVisible() then out[#out + 1] = row end
            -- A row with more than one stop of its own (a pick list's switch and name).
            for _, stop in ipairs(row.padStops or {}) do
                if not row.leaving and stop:IsVisible() then out[#out + 1] = stop end
            end
        end
    end
    return out
end

-- Left and right between settings go across to the setting beside this one,
-- as in the game's Settings window. Left of the first column is the page in
-- the rail. Without this the game's guess often jumped up to the tabs.
-- Set as plain frame targets (the game's jump overrides) when the D-pad lands
-- on a row, so they follow whatever the page shows now.
Panel.COLUMN_SLACK = 20

local function aim(b, dir, target)
    if target then
        SmartNavigation_AddJumpNavigationOverride(b, dir, target)
    else
        SmartNavigation_ClearJumpNavigationOverridesInDirection(b, dir)
    end
end

-- The nearest row by height in the column next to this row's, on the given
-- side (1 right, -1 left), or nil when there is no column that way.
local function across(rows, row, side)
    local x, top = row:GetLeft(), row:GetTop()
    if type(x) ~= "number" or type(top) ~= "number" then return nil end
    local column
    for _, r in ipairs(rows) do
        local l = r:GetLeft()
        if type(l) == "number" and (l - x) * side > Panel.COLUMN_SLACK
            and (not column or (l - column) * side < 0) then column = l end
    end
    if not column then return nil end
    local best, gap
    for _, r in ipairs(rows) do
        local l, t = r:GetLeft(), r:GetTop()
        if type(l) == "number" and type(t) == "number" and math.abs(l - column) <= Panel.COLUMN_SLACK then
            local d = math.abs(t - top)
            if not best or d < gap then best, gap = r, d end
        end
    end
    return best
end

function Panel.PadAim(row)
    if InCombatLockdown() or type(SmartNavigation_AddJumpNavigationOverride) ~= "function"
        or type(SMART_NAV_INPUT_DIRECTION) ~= "table" then return end
    local D = SMART_NAV_INPUT_DIRECTION
    local rows = Panel.PadRows()
    aim(row, D.RIGHT, across(rows, row, 1))
    aim(row, D.LEFT, across(rows, row, -1) or Panel.RailRow(current))
end

-- What the page shows changed in place (a search's results, another tab or
-- card, Design mode): Right from the page in the rail aims at what shows now,
-- and Pad.Settle lets the game learn the new rows and moves a D-pad left on a
-- row that just hid to the window's padFallback (else the game moves on from
-- the hidden row: Up from a row of the old tab landed on the section list).
function Panel.PadChanged()
    if not (frame and frame:IsShown()) or InCombatLockdown() or not (DUI.Pad and DUI.Pad.On()) then return end
    local b = Panel.RailRow(current)
    if b then Panel.PadAimList(b) end
    DUI.Pad.Settle()
end

-- Right from the page in the rail goes into the page, like A.
function Panel.PadAimList(b)
    if InCombatLockdown() or type(SmartNavigation_AddJumpNavigationOverride) ~= "function"
        or type(SMART_NAV_INPUT_DIRECTION) ~= "table" then return end
    aim(b, SMART_NAV_INPUT_DIRECTION.RIGHT, Panel.FirstStop())
end

-- The game picks a named target (Right from the rail, Left and Right across
-- columns, a version's Up and Down) even when it is scrolled out of view, and
-- only its own nearest-stop moves scroll. So the page follows whatever the
-- D-pad lands on.
Panel.PAD_REVEAL = 12   -- room kept above or below a stop brought into view

function Panel.PadReveal(b)
    local child = scroll:GetScrollChild()
    if not (child and b and b.GetTop) then return end
    local up = b
    while up and up ~= child do up = up:GetParent() end
    if not up then return end
    local top, at, bottom = child:GetTop(), b:GetTop(), b:GetBottom()
    local sTop, sBottom = scroll:GetTop(), scroll:GetBottom()
    for _, v in ipairs({ top, at, bottom, sTop, sBottom }) do
        if type(v) ~= "number" then return end
    end
    local y, h, view, cur = top - at, at - bottom, sTop - sBottom, scroll:GetVerticalScroll()
    local to = cur
    if y < cur then to = y - Panel.PAD_REVEAL
    elseif y + h > cur + view then to = y + h + Panel.PAD_REVEAL - view end
    local range = scrollRange(scroll)
    to = math.max(0, math.min(to, range))
    if to ~= cur then scroll:SetVerticalScroll(to) end
end

-- The game's own windows that can open this one. Daylight UI closes them with a
-- plain Hide, which the game's controller list never hears about.
Panel.OPENERS = { "GameMenuFrame", "SettingsPanel" }

-- One of those left on the list while hidden kept the D-pad and face buttons
-- away from the action bars after this window closed. This window is listed by
-- now, so taking the hidden one off can't leave the list empty.
local function dropOpeners()
    if not (frame and frame:IsShown()) then return end
    for _, name in ipairs(Panel.OPENERS) do
        local g = _G[name]
        if type(g) == "table" and not g:IsShown() then DUI.Pad.KeepOff(g) end
    end
end

function Panel.PadKeys()
    -- A moment later: the game is still handing the D-pad over when this runs.
    frame.padOnFocus = function(on) if on then C_Timer.After(0, dropOpeners) end end
    frame.padScroll = scroll
    frame.SmartNavigationOnSelect = function(_, b) Panel.PadReveal(b) end
    -- On open the D-pad starts on the current page in the rail, like the game's
    -- Settings window (SmartNavPanelInfoAdded).
    frame.padFirst = function() return Panel.RailRow(current) end
    frame.padSelect = function(at)
        if not (at and at.padRow) then return nil end
        if not at.padA or at.disabled then return false end
        local t = at.item.type
        if t == "slider" then
            return at.padEditing and (DONE or L["Done"]) or L["Change"]
        elseif t == "toggle" then
            return Options.Get(at.page, at.item) == true and L["Turn off"] or L["Turn on"]
        elseif t == "dropdown" then
            return L["Choose"]
        elseif t == "color" then
            return COLOR or L["Color"]
        elseif t == "gradient" then
            return L["Dark end"]
        elseif t == "button" and at.control.text then
            return at.control.text:GetText()
        end
    end
    -- What was typed on Home's line, when Home shows.
    local function homeLine()
        local home = DUI.OptionsHome and DUI.OptionsHome.Current()
        if not (home and home:IsVisible() and home.line) then return nil end
        local text = home.line:GetText()
        if type(text) == "string" and text ~= "" then return home.line end
    end
    -- A module's dot on a row of the rail: the D-pad's Right goes into the page,
    -- so X switches the module from the row instead.
    local function dotOf(at)
        local d = at and at.dot
        if d and d:IsShown() and (d.state == "on" or d.state == "off") then return d end
    end
    frame.padKeys = {
        -- B clears a search before it closes the window, as Escape does.
        { key = "B", follow = true, label = L["Clear"],
          when = function() return homeLine() ~= nil or searching() end,
          run = function()
              local line = homeLine()
              if line then
                  line:SetText("")
                  line:ClearFocus()
              else
                  nav.searchBox:SetText("")
                  Panel.Search("")
              end
          end },
        { key = "X", label = function(at)
              return dotOf(at) and dotOf(at).state == "on" and L["Turn off"] or L["Turn on"]
          end,
          run = function(at) dotOf(at):Click() end,
          when = function(at) return dotOf(at) ~= nil end },
        { key = "X", label = L["Light end"], run = function(at) at.padX() end,
          when = function(at) return at ~= nil and at.padX ~= nil and not at.disabled end },
        { key = "Y", label = RESET or L["Reset"], run = function(at)
              Options.ResetItem(at.page, at.item)
              W.Redraw(at, at.page, at.item)   -- as the reset arrow does
          end,
          when = function(at)
              return at ~= nil and at.padRow == true and not at.disabled and at.reset ~= nil and at.reset:IsShown()
          end },
    }
    frame.padTabs = function()
        local list, at = {}, nil
        if tabRow:IsShown() then
            local pf = pageFrames[current]
            for _, b in ipairs(tabRow.buttons) do
                if b:IsShown() then
                    list[#list + 1] = b
                    if pf and b.tab == pf.tab then at = #list end
                end
            end
            frame.padTabsLabel = L["Tabs"]
            return list, at
        end
        -- Else the open group's pages.
        for _, b in ipairs(nav.OpenPages()) do
            if b:IsShown() then
                list[#list + 1] = b
                if b.pageId == current then at = #list end
            end
        end
        frame.padTabsLabel = L["Pages"]
        return list, at
    end
end

-- Parent for a page being built. With the controller UI on, build it off to
-- the side: the game rescans the whole window for every frame created inside
-- it (it hooks CreateFrame), and hundreds of frames froze the game for 5 s.
-- The finished page moves in and the game scans once.
function Panel.PageHome()
    if not DUI.Pad.On() then return scroll end
    if not Panel.offstage then
        Panel.offstage = CreateFrame("Frame", nil, UIParent)
        Panel.offstage:SetSize(1, 1)
        Panel.offstage:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -64, -64)
    end
    return Panel.offstage
end

function Panel.Show(id)
    if not frame then build() end
    hiddenForUnlock = false
    -- Only slide when switching inside an open window. Opening has its own
    -- fade, and leaving search just swaps in place.
    local from = Panel.IsShown() and query == "" and current or nil
    if searching() then dropSearch() end
    id = id or current or "home"
    if not Options.GetPage(id) then id = "home" end
    local page = Options.GetPage(id)
    if not page then return end
    Options.Sweep(page)
    W.CloseMenu()
    resetPage.Disarm()   -- don't carry an armed reset over to a new page
    current = id
    -- However a page is opened, its group shows it unfolded.
    nav.folded = nil
    -- Page state first, e.g. which raid size the raid pages edit.
    if page.onShow then page.onShow() end
    -- Coming from Home, which has no header: its words fade in rather than
    -- swapping out words that were never on show.
    local headerWas = header:IsVisible()
    layoutFrame()
    if not pageFrames[id] then
        local pf = W.Page(Panel.PageHome(), page, contentWidth(), Panel.PageHome)
        -- A tab's cards made off the window: the page is back, so it scrolls
        -- in the window again and the game learns its new rows once.
        pf.onBuilt = function()
            if pageFrames[current] ~= pf then return end
            seat(pf)
            DUI.Pad.Rescan(frame)
        end
        pageFrames[id] = pf
    end
    for pid, pf in pairs(pageFrames) do pf:SetShown(pid == id) end
    if pageFrames[id].tabs then pageFrames[id].SetTab(pageFrames[id].tabs[1]) end
    sampleStrip.SetPage(page)
    seat(pageFrames[id])
    scroll:SetVerticalScroll(0)
    -- Pages further down the list slide up from below, and vice versa.
    local switched = from and from ~= id
    fillHeader(page, switched and headerWas)
    lastPage[Nav.KeyOf(id) or page.section] = id
    -- The test preview follows you to the next frame's page.
    if DUI.testSolo and page.preview then DUI.SetTestSolo(page.preview) end
    -- Above whatever else shares its layer: a unit frame's portrait or the frame
    -- itself can be put on this one.
    if not Panel.IsShown() then frame:Raise() end
    frame:Show()
    Panel.Refresh()
    syncUndo()
    DUI.Pad.Rescan(frame)
    DUI.Pad.Refresh(frame)   -- LB/RB now cycle this page's tabs or its group's pages
    if switched then
        cardsIn(pageFrames[id])
        if not headerWas then fadeInWords() end
        fadeInExtras()
    end
end

-- Opens a rail entry (a group, or a plugin's section) on the page last shown
-- in it this session, or its first. A group whose module is off lists no
-- pages, so it opens nothing. The group of the page on show folds its pages
-- away instead, or unfolds them again: the page stays, and the rest of the
-- rail comes back into reach.
function Panel.ShowGroup(key)
    local pages = Nav.PagesOf(key)
    if not pages[1] then return end
    if frame and nav and current and pages[2] and Nav.KeyOf(current) == key then
        nav.folded = nav.folded ~= key and key or nil
        -- Only the rail changes. A full refresh re-read every setting and
        -- redrew the live sample, a hitch on a big page like Unit frames.
        nav.Layout(navState())
        Panel.PadChanged()
        return
    end
    local want = lastPage[key]
    for _, id in ipairs(pages) do
        if id == want then return Panel.Show(want) end
    end
    return Panel.Show(pages[1])
end

-- Opens the window on the results for text, as if typed in the rail's box
-- (Home's "See all" uses it).
function Panel.ShowResults(text)
    if not Panel.IsShown() then Panel.Show() end
    nav.searchBox:SetText(text or "")
    Panel.Search(text or "")
end

-- The rail's box changed. The search waits for a rest in the typing: the first
-- letters fit hundreds of rows, all drawn for nothing when more follow. An
-- emptied box ends the search at once.
Panel.TYPE_REST = 0.12   -- seconds
local typed = 0
function Panel.Typed(text)
    typed = typed + 1
    local mine = typed
    if trim(text) == "" then return Panel.Search("") end
    C_Timer.After(Panel.TYPE_REST, function()
        if mine == typed then Panel.Search(nav.searchBox:GetText() or "") end
    end)
end

-- With MIN_QUERY letters or more, results replace the page. Clearing the
-- search restores the page and its scroll position.
function Panel.Search(text)
    local q = string.lower(trim(text))
    if #q < Panel.MIN_QUERY then q = "" end
    if q == query then return end
    local was = query
    query = q
    -- B's meaning follows the search (clear it, or close the window).
    if DUI.Pad.On() then DUI.Pad.Refresh(frame) end
    W.CloseMenu()
    local pf = frame and pageFrames[current]
    if not pf then return end
    if query ~= "" then
        if was == "" then pageScroll = scroll:GetVerticalScroll() end
        pf:Hide()
        sampleStrip.SetPage(nil)
        results:Show()
        scroll:SetScrollChild(results)
        scroll:SetVerticalScroll(0)
        Panel.Refresh()
        -- Animate in once; more letters only refill it.
        if was == "" then
            DUI.Motion.SlideListIn(results, 0, -Panel.SLIDE)
            fadeInWords()
            fadeInExtras()
        end
        Panel.PadChanged()
        return
    end
    local page = Options.GetPage(current)
    results:Hide()
    pf:Show()
    seat(pf)
    sampleStrip.SetPage(page)
    fillHeader(page, true)
    Panel.Refresh()
    scroll:SetVerticalScroll(math.min(scrollRange(scroll), pageScroll))
    -- The page's cards lift back in, the header's words through "Search".
    cardsIn(pf)
    fadeInExtras()
    updateScrollBar()
    Panel.PadChanged()
end

-- Opens a result heading's page at those settings.
function Panel.OpenResult(pageId, keys)
    Panel.Show(pageId)   -- also ends the search quietly
    Panel.JumpTo(keys)
end

-- Another thing picked in a pick list (W.PickList): its settings' cards land
-- at once and slide in from its side, as a tab's do. From a search's rows the
-- page opens first.
function Panel.PickSwap(pageId, groups, dir)
    if not Panel.IsShown() then return end
    if current ~= pageId or query ~= "" then
        Panel.Show(pageId)
        return
    end
    local pf = pageFrames[current]
    if not pf then return end
    pf.laidFor = nil
    Panel.Refresh()
    local only = {}
    for _, g in ipairs(groups) do only[g] = true end
    cardsIn(pf, Panel.SLIDE * (dir or 1), only)
end

-- Switches tabs; the cards slide in from the tab's side.
function Panel.SetTab(name)
    local pf = pageFrames[current]
    if not (pf and pf.tabs) or pf.tab == name then return end
    local from, to = 0, 0
    for i, t in ipairs(pf.tabs) do
        if t == pf.tab then from = i end
        if t == name then to = i end
    end
    pf.SetTab(name)
    scroll:SetVerticalScroll(0)
    Panel.Refresh()
    cardsIn(pf, Panel.SLIDE * (to > from and 1 or -1))
    Panel.PadChanged()
end

-- Jumps to settings, e.g. from a click on the live sample. Scrolls to the
-- first one with every card still shown and highlights the rows. Clears a
-- search that would hide them. A setting that's currently
-- hidden (it depends on another) scrolls to its card instead.
-- Returns the highlighted rows.
-- The page of the same module holding one of these settings, when the one
-- showing has none of them: a sample shared by every page of a module (the
-- nameplates') points at settings on its other pages.
local function pageHolding(keys)
    local here = Options.GetPage(current)
    if not (here and here.scope) then return nil end
    local want = {}
    for _, key in ipairs(keys) do want[key] = true end
    for id, page in Options.Pages() do
        if id ~= current and page.scope == here.scope and not (page.hidden and page.hidden()) then
            for _, group in ipairs(page.groups or {}) do
                for _, item in ipairs(group.items or {}) do
                    if item.key and want[item.key] then return id end
                end
            end
        end
    end
end

-- title: light the title of the card it is on instead of the setting.
function Panel.JumpTo(keys, title)
    local pf = pageFrames[current]
    if not pf then return {} end
    if searching() then clearSearch() end
    local found = false
    for _, key in ipairs(keys) do
        if pf.Find(key) then found = true break end
    end
    if not found then
        local other = pageHolding(keys)
        if other then
            Panel.Show(other)
            pf = pageFrames[current]
            if not pf then return {} end
        end
    end
    local holder
    for _, key in ipairs(keys) do
        local card = pf.Find(key)
        -- Picker cards: select the thing the setting belongs to.
        if card and card.group.reveal then card.group.reveal(key) end
        holder = holder or card
    end
    -- On a tabbed page, switch to the first setting's tab with all cards.
    if pf.tabs and holder then pf.SetTab(holder.tab) end
    Panel.Refresh()
    -- A setting inside a card closed by its own switch, or the switch itself,
    -- lights the card's title line; the switch stays as the player set it.
    -- The topmost setting's card title comes into view too when it and every
    -- lit row still fit, so the rows read under their card's name.
    local rows, lit, at, cardTop, bottom = {}, {}, nil, nil, 0
    for _, key in ipairs(keys) do
        local card, row = pf.Find(key)
        -- A row its page draws its own way (Home's quick actions) lights there.
        local own = row and row.item.drawnBy and DUI.OptionsHome and DUI.OptionsHome.LightFor(row.item)
        if own then
            lit[#lit + 1] = own
        elseif card and card:IsShown() then
            local y = card.offsetY or 0
            local top = y
            if title and card.head then
                bottom = math.max(bottom, y + (row.offsetY or 0) + row:GetHeight())
                lit[1] = card.head
            elseif row:IsShown() then
                y = y + (row.offsetY or 0)
                bottom = math.max(bottom, y + row:GetHeight())
                rows[#rows + 1] = row
                lit[#lit + 1] = row
            elseif card.head and (card.closed or row == card.switchRow) then
                local seen = false
                for _, f in ipairs(lit) do seen = seen or f == card.head end
                if not seen then lit[#lit + 1] = card.head end
            end
            if not at or y < at then at, cardTop = y, top end
        end
    end
    if at then
        if cardTop < at and bottom - cardTop + 2 * Panel.JUMP_MARGIN <= scrollView then at = cardTop end
        local max = scrollRange(scroll)
        scroll:SetVerticalScroll(math.min(max, math.max(0, at - Panel.JUMP_MARGIN)))
        updateScrollBar()
    end
    W.Flash(lit)
    return rows
end

-- Applies a new size after a grip drag: clamped, saved per account, page
-- reflowed.
function Panel.Resize(w, h)
    if not frame then build() end
    w, h = clamp(w, h)
    frame:SetSize(w, h)
    local k = Panel.Scale()
    DUI.DB.Root().optionsWindow = { w = w, h = h, scale = k ~= 1 and k or nil }
    if current then
        layoutFrame()
        Panel.Refresh()
    end
end

-- Rescaling keeps the window centered where it was, and shrinks it if it
-- no longer fits the screen.
function Panel.SetScale(v)
    if not frame then build() end
    local old = frame:GetScale()
    local cx, cy = frame:GetCenter()
    local root = DUI.DB.Root()
    local s = type(root.optionsWindow) == "table" and root.optionsWindow or {}
    root.optionsWindow = s
    s.scale = v ~= 1 and v or nil
    v = Panel.Scale()
    frame:SetScale(v)
    if type(cx) == "number" and type(cy) == "number" then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * old / v, cy * old / v)
    end
    local w, h = frame:GetWidth(), frame:GetHeight()
    local cw, ch = clamp(w, h)
    if cw ~= math.floor(w + 0.5) or ch ~= math.floor(h + 0.5) then Panel.Resize(cw, ch) end
end

function Panel.Toggle()
    if Panel.IsShown() then
        DUI.Motion.Vanish(frame)
    else
        Panel.Show()
    end
end

-- A window that's fading out counts as closed, so a toggle reopens it.
function Panel.IsShown() return frame ~= nil and DUI.Motion.Shown(frame) end
function Panel.Current() return current end
function Panel.Frame() return frame end
function Panel.Scroll() return scroll end
function Panel.SearchBox() return nav and nav.searchBox end
function Panel.PageFrame(id) return pageFrames[id or current] end
function Panel.ResetButton() return resetPage end
function Panel.UndoButton() return undoButton end
function Panel.TestSwitch() return testSwitch end
function Panel.DesignSwitch() return designSwitch end

-- Design mode for the current page, remembered for the session.
function Panel.SetDesign(on)
    if not current then return end
    designPages[current] = on == true or nil
    Panel.Refresh()
    Panel.PadChanged()
end
function Panel.Strip() return sampleStrip end
function Panel.BugButton() return nav and nav.bug end
function Panel.Tabs() return tabRow end
function Panel.Results() return results end
function Panel.EmptyText() return emptyText end
function Panel.Header() return header end
function Panel.Nav() return nav end
-- A rail entry's row: a group id, or a plugin's section id.
function Panel.GroupButton(key) return nav and nav.groupButtons[key] end
-- An unfolded page row (nil or hidden while its group is closed).
function Panel.PageButton(pageId) return nav and nav.pageButtons[pageId] end
-- The row a page is picked on: its own, or its one-page group's.
function Panel.RailRow(pageId) return nav and nav.RowOf(pageId) end

-- Every setting change lays the whole window out again. A slider held down on a page with no preview
-- changes a setting at every step, many times a frame on a fast machine, so these refreshes keep
-- Panel.REDRAW_EVERY apart: the first at once, the rest as one trailing refresh.
local lastRefresh, refreshQueued = -1, false
local function refreshIfShown()
    if not Panel.IsShown() then return end
    local wait = Panel.REDRAW_EVERY - (GetTime() - lastRefresh)
    if not DUI.Options.sliderHeld or wait <= 0 or not C_Timer then
        lastRefresh = GetTime()
        return Panel.Refresh()
    end
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(wait, function()
        refreshQueued, lastRefresh = false, GetTime()
        if Panel.IsShown() then Panel.Refresh() end
    end)
end

-- General changes trigger a style repaint next frame, and StyleChanged below
-- refreshes the window then, so skip it here to avoid doing it twice. In
-- combat the repaint is deferred, so refresh now. Settings marked
-- DUI.NoRepaint also refresh here, or their switches never show the click.
--
-- Unlocking hides the window so it's not in the way, and locking again puts
-- it back where it was. Opening the window while unlocked cancels that.
DUI.On("SettingChanged", function(scope, path)
    if Options.Undo.busy then return end   -- an undo refreshes once, when everything is back
    if scope == "general" and not DUI.NoRepaint(path) and not InCombatLockdown() then return end
    refreshIfShown()
end)
DUI.On("UnlockChanged", function(unlocked)
    if unlocked then
        if Panel.IsShown() then
            local pf = pageFrames[current]
            hiddenForUnlock, hiddenPage, hiddenScroll = true, current, scroll:GetVerticalScroll()
            hiddenTab = pf and pf.tab
            DUI.Motion.Vanish(frame)
        end
    elseif hiddenForUnlock then
        hiddenForUnlock = false
        Panel.Show(hiddenPage)
        -- Show resets to the first tab, so restore the one that was open.
        local pf = pageFrames[current]
        if pf and current == hiddenPage then
            if pf.tabs and hiddenTab then pf.SetTab(hiddenTab) end
            Panel.Refresh()
        end
        scroll:SetVerticalScroll(hiddenScroll)
        updateScrollBar()
    else
        refreshIfShown()
    end
end)
DUI.On("TestModeChanged", refreshIfShown)
DUI.On("StyleChanged", function()
    if Panel.IsShown() then
        layoutFrame()
        Panel.Refresh()
    end
end)
DUI.On("OptionsChanged", function()
    if Panel.IsShown() then nav.Layout(navState()) end
end)
-- The controller mode lists and unlists the Controller section's pages. A page
-- that just unlisted can't stay in view, so the window goes back Home.
DUI.On("PadChanged", function()
    if not Panel.IsShown() then return end
    if Options.GetPage(current) then return refreshIfShown() end
    Panel.Show()
end)

-- ---------------------------------------------------------------------
-- Entry points: /dui, the addon compartment and the game's AddOns settings.
-- ---------------------------------------------------------------------

DUI.RegisterCommand("", Panel.Toggle, function() return L["/dui - open options"] end)

function DaylightUI_OpenOptions() Panel.Toggle() end

DUI.On("Login", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    DUI.SafeCall(function()
        local f = CreateFrame("Frame")
        local b = W.Button(f, L["Open DaylightUI options"], 28)
        b:SetWidth(220)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
        b:SetScript("OnClick", function()
            if SettingsPanel then DUI.Win.HideGame(SettingsPanel) end
            Panel.Show()
        end)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(f, "DaylightUI"))
    end)
end)
