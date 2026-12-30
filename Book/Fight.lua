-- Keeps this spellbook usable in combat (setting fightBook) instead of
-- handing over to the game's book. The window itself is never protected, so
-- it can still open, fade and refresh in combat. Everything that must be
-- secure lives on a separate layer, Fight.h, parented to UIParent and never
-- anchored to the window, since a protected child would make the window
-- protected too.
--
--   - One secure cast button per spell row, laid out ahead out of combat
--     whenever the list changes while the book is shut, and checked again on
--     PLAYER_REGEN_DISABLED (the last moment that's allowed), which then only
--     writes what changed. The mouse wheel scrolls them in a
--     secure snippet and reports the offset back (Fight.Scrolled) so the
--     visible rows follow.
--   - The spellbook and talent keys get override bindings to secure toggles
--     that open that page, or close it if it's already showing.
--   - The close button, the tabs and Escape each get a secure button on top,
--     so the layer always knows whether the book is open.
--   - Each section chip gets one too, which scrolls the cast buttons straight
--     to its section the way the wheel does.
--   - A spell group's row opens a secure tray beside it (retail), with a cast
--     button per spell; Groups.lua's own tray follows it.
--
-- Insecure code can't update secure attributes in combat, so the cast list is
-- frozen when the fight starts: search, folds, the switches and the More menu
-- wait (Spells.Freeze), and the window can't move or resize (Win.Held).
-- Dragging spells to bars needs the game's book; turning the setting off
-- restores that.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local Win = DUI.Win

local Fight = {}
ns.Fight = Fight

Fight.NAME = "DaylightUIBookFight"
-- Binding names from Bindings_Camelot.xml and the page each opens.
Fight.KEYS = { { "TOGGLESPELLBOOK", "spells" }, { "TOGGLEPETBOOK", "spells" }, { "TOGGLETALENTS", "talents" } }
Fight.PAGES = { "spells", "talents", "training" }
Fight.TOGGLES = { spells = Fight.NAME .. "Spells", talents = Fight.NAME .. "Talents" }

-- Shows the close button, tabs, list and chips for the current page, and binds
-- Escape to close while open.
Fight.REFRESH = [[
    self:RunAttribute("shuttray")
    local open, page = self:GetAttribute("open"), self:GetAttribute("page") or "spells"
    local a, close, list = self:GetFrameRef("anchor"), self:GetFrameRef("close"), self:GetFrameRef("list")
    local chips = self:GetFrameRef("chips")
    if open then
        close:ClearAllPoints()
        close:SetPoint("TOPLEFT", a, "TOP", close:GetAttribute("x-" .. page) or 0, close:GetAttribute("y") or 0)
        close:Show()
        self:SetBindingClick(true, "ESCAPE", close:GetName())
    else
        close:Hide()
        self:ClearBinding("ESCAPE")
    end
    for i = 1, self:GetAttribute("tabs") or 0 do
        local t = self:GetFrameRef("tab" .. i)
        if open then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", a, "TOP", t:GetAttribute("x-" .. page) or 0, t:GetAttribute("y") or 0)
            t:Show()
        else
            t:Hide()
        end
    end
    if open and page == "spells" then
        list:Show()
        chips:Show()
    else
        list:Hide()
        chips:Hide()
    end
]]

-- Closing takes the game's own book along (h's "shut"), if it was open under
-- this one as the fight started. It has to go from here, in secure code: hidden
-- from Daylight UI's own after the fight, its OnHide left the addon's taint on the
-- game's spellbook menu button, whose next click then opened a tainted book, and
-- every cooldown update on its spell slots errored in a fight.
Fight.SHUT = [[
    self:SetAttribute("open", false)
    local game = self:GetFrameRef("game")
    if game and game:IsShown() then game:Hide() end
]]

-- A group's tray: one open at a time, and the visible one is told.
Fight.SHUT_TRAY = [[
    local was = self:GetAttribute("tray")
    if was then
        self:SetAttribute("tray", false)
        self:GetFrameRef("tray" .. was):Hide()
        if self:GetAttribute("open") then self:SetBindingClick(true, "ESCAPE", self:GetFrameRef("close"):GetName()) end
        self:CallMethod("Tray", 0)
    end
]]
-- A click on a group's row. The tray lines up with the row unless that would take
-- it past the page's bottom (Groups.Spot).
Fight.OPEN_TRAY = [[
    local h, i = self:GetFrameRef("h"), self:GetAttribute("i")
    local was = h:GetAttribute("tray")
    h:RunAttribute("shuttray")
    if was == i then return end
    local list, tray = h:GetFrameRef("list"), h:GetFrameRef("tray" .. i)
    local top = math.min((tray:GetAttribute("y") or 0) - (list:GetAttribute("at") or 0), tray:GetAttribute("low") or 0)
    tray:ClearAllPoints()
    tray:SetPoint("TOPLEFT", list, "TOPLEFT", tray:GetAttribute("x") or 0, -top)
    tray:Show()
    h:SetAttribute("tray", i)
    h:SetBindingClick(true, "ESCAPE", h:GetFrameRef("trayesc"):GetName())   -- the tray first, then the book
    h:CallMethod("Tray", i)
]]

-- Open on this page, or close if it's already showing.
Fight.TOGGLE = [[
    local h = self:GetFrameRef("h")
    local want = self:GetAttribute("page")
    if h:GetAttribute("open") and h:GetAttribute("page") == want then
        h:RunAttribute("shut")
    else
        h:SetAttribute("open", true)
        h:SetAttribute("page", want)
    end
    h:RunAttribute("refresh")
]]
Fight.CLOSE = [[
    local h = self:GetFrameRef("h")
    h:RunAttribute("shut")
    h:RunAttribute("refresh")
]]
Fight.TAB = [[
    local h = self:GetFrameRef("h")
    h:SetAttribute("page", self:GetAttribute("page"))
    h:RunAttribute("refresh")
]]

-- Position the cast buttons for scroll offset `at`, clipped to the visible
-- part of each row and hidden when the row is out of view.
Fight.LAY = [[
    self:GetFrameRef("h"):RunAttribute("shuttray")
    local at, view = self:GetAttribute("at") or 0, self:GetAttribute("view") or 0
    for i = 1, self:GetAttribute("n") or 0 do
        local b = self:GetFrameRef("b" .. i)
        local y, h = (b:GetAttribute("y") or 0) - at, b:GetAttribute("h") or 0
        local top, bottom = math.max(y, 0), math.min(y + h, view)
        if bottom - top >= 1 then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", "$parent", "TOPLEFT", b:GetAttribute("x") or 0, -top)
            b:SetHeight(bottom - top)
            b:Show()
        else
            b:Hide()
        end
    end
]]
Fight.WHEEL = [[
    local at = (self:GetAttribute("at") or 0) - delta * (self:GetAttribute("step") or 40)
    at = math.max(0, math.min(self:GetAttribute("max") or 0, at))
    if at == self:GetAttribute("at") then return end
    self:SetAttribute("at", at)
    self:RunAttribute("lay")
    self:CallMethod("Scrolled", at)
]]
-- A section chip: straight to its section's offset, worked out before the fight.
Fight.CHIP = [[
    local list, at = self:GetFrameRef("list"), self:GetAttribute("to")
    if not at or at == list:GetAttribute("at") then return end
    list:SetAttribute("at", at)
    list:RunAttribute("lay")
    list:CallMethod("Scrolled", at)
]]

-- Off with the controller UI, which always uses the game's windows, and while
-- the player has picked the game's book.
function Fight.On()
    return Fight.h ~= nil and DUI.bookOwnWindow == true and ns.Setting("fightBook") ~= false and not (DUI.Pad and DUI.Pad.On())
end

-- True while the secure layer is in charge and the book is open.
function Fight.Holds()
    return Fight.armed == true and Fight.h:GetAttribute("open") == true
end

local function above(f)
    local strata = f:GetFrameStrata()
    for i, s in ipairs(Win.CAST_STRATA) do
        if s == strata then return Win.CAST_STRATA[math.min(i + 1, #Win.CAST_STRATA)] end
    end
    return "HIGH"
end

local function run(target, name, ...)
    local fn = target and target:GetScript(name)
    if fn then fn(target, ...) end
end

-- Secure button over one of the window's buttons. It forwards hover and,
-- after the snippet, the click, so the real button still animates and plays its sound.
local function cover(h, name, target, snippet)
    local b = CreateFrame("Button", name, h, "SecureHandlerClickTemplate")
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("_onclick", snippet)
    SecureHandlerSetFrameRef(b, "h", h)
    b:SetScript("OnEnter", function() run(target, "OnEnter") end)
    b:SetScript("OnLeave", function() run(target, "OnLeave") end)
    b:SetScript("PostClick", function(_, button) if target then target:Click(button) end end)
    b:Hide()
    return b
end

-- Created on demand as the list grows.
local function castButton(i)
    local list = Fight.h.list
    local b = Fight.casts[i]
    if b then return b end
    b = CreateFrame("Button", Fight.NAME .. "Cast" .. i, list, "SecureActionButtonTemplate")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)   -- cast on release, like Win.Caster
    b:SetScript("OnEnter", function(self) if self.row and ns.Spells then ns.Spells.Enter(self.row) end end)
    b:SetScript("OnLeave", function(self) if self.row and ns.Spells then ns.Spells.Leave(self.row) end end)
    -- The secure click only casts unmodified clicks; modified ones (links) go here.
    b:SetScript("PostClick", function(self, button) if self.row and ns.Spells then ns.Spells.Modified(self.row, button) end end)
    b:Hide()
    SecureHandlerSetFrameRef(list, "b" .. i, b)
    Fight.casts[i] = b
    return b
end

-- Built with the window, out of combat. Nothing shows until combat starts.
function Fight.Build(f)
    if Fight.h then return end
    -- After a /reload in combat, secure frames can't be created yet. Until
    -- it's built, Fight.On is false and the game's book is used.
    if InCombatLockdown() then
        DUI.AfterCombat(function() Fight.Build(f) end, "bookFight")
        return
    end
    local ok, h = DUI.SafeReturn(CreateFrame, "Frame", Fight.NAME, UIParent, "SecureHandlerBaseTemplate")
    if not ok or type(h) ~= "table" then return end
    Fight.h, Fight.casts = h, {}
    h:SetAllPoints(UIParent)
    h:EnableMouse(false)
    h:SetFrameStrata(above(f))
    h:SetAttribute("refresh", Fight.REFRESH)
    h:SetAttribute("shut", Fight.SHUT)
    h:SetAttribute("shuttray", Fight.SHUT_TRAY)
    h:SetAttribute("open", false)
    h.Tray = function(_, i) Fight.TrayMoved(i) end
    h.anchor = CreateFrame("Frame", nil, h, "SecureHandlerBaseTemplate")
    h.anchor:SetSize(1, 1)
    SecureHandlerSetFrameRef(h, "anchor", h.anchor)
    h.close = cover(h, Fight.NAME .. "Close", f.close, Fight.CLOSE)
    SecureHandlerSetFrameRef(h, "close", h.close)
    local esc = CreateFrame("Button", Fight.NAME .. "TrayEscape", h, "SecureHandlerClickTemplate")
    esc:RegisterForClicks("LeftButtonUp")
    esc:SetAttribute("_onclick", [[ self:GetFrameRef("h"):RunAttribute("shuttray") ]])
    SecureHandlerSetFrameRef(esc, "h", h)
    SecureHandlerSetFrameRef(h, "trayesc", esc)
    h.tabs = {}
    for i, tab in ipairs(f.tabs or {}) do
        local t = cover(h, Fight.NAME .. "Tab" .. i, tab, Fight.TAB)
        t:SetAttribute("page", tab.id)
        h.tabs[i] = t
        SecureHandlerSetFrameRef(h, "tab" .. i, t)
    end
    h:SetAttribute("tabs", #h.tabs)
    h.toggles = {}
    for page, name in pairs(Fight.TOGGLES) do
        local t = CreateFrame("Button", name, h, "SecureHandlerClickTemplate")
        t:RegisterForClicks("AnyDown")   -- open on key press, like the game
t:SetAttribute("_onclick", Fight.TOGGLE)
        t:SetAttribute("page", page)
        SecureHandlerSetFrameRef(t, "h", h)
        t:SetScript("PostClick", function() Fight.Follow() end)
        t:SetSize(1, 1)
        t:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
        t:EnableMouse(false)   -- clicked by bindings only
        h.toggles[page] = t
    end
    local list = CreateFrame("Frame", nil, h, "SecureHandlerMouseWheelTemplate")
    list:SetClipsChildren(true)
    list:EnableMouse(false)   -- leave hover to the rows, only take the wheel
    list:EnableMouseWheel(true)
    list:SetAttribute("lay", Fight.LAY)
    list:SetAttribute("_onmousewheel", Fight.WHEEL)
    list.Scrolled = function(_, at) Fight.Scrolled(at) end
    list:Hide()
    h.list = list
    SecureHandlerSetFrameRef(h, "list", list)
    SecureHandlerSetFrameRef(list, "h", h)
    -- Holds the chips' covers (layChips), so they show and hide together.
    local chips = CreateFrame("Frame", nil, h, "SecureHandlerBaseTemplate")
    chips:SetAllPoints(h)
    chips:EnableMouse(false)
    chips:Hide()
    chips.covers = {}
    h.chips = chips
    SecureHandlerSetFrameRef(h, "chips", chips)
    f.held = function() return Fight.armed == true end
    -- Safety net: if the window closes behind the layer's back, an open layer
    -- would leave invisible cast buttons on screen, so reopen the window.
    f:HookScript("OnHide", function()
        if Fight.Holds() and not Win.IsOpen(f) then return ns.Window.Open(Fight.h:GetAttribute("page")) end
        if not Win.IsOpen(f) then Fight.DropKeys() end
    end)
end

-- Pin the layer to the window's top center so the close button, tabs and
-- list line up on every page.
local function anchorTo(f)
    local p, rel, rp, x, y = f:GetPoint(1)
    if p ~= "TOP" or (rel ~= nil and rel ~= UIParent) or type(x) ~= "number" or type(y) ~= "number" then return false end
    Fight.point = { rp or "TOP", x, y }
    local h = Fight.h
    h:SetScale(f:GetScale() or 1)
    h.anchor:ClearAllPoints()
    h.anchor:SetPoint("TOP", UIParent, rp or "TOP", x, y)
    return true
end

-- Precompute close and tab positions per page from each page's width,
-- matching Win.Header and Win.Tabs.
local function layHeader(f)
    local h = Fight.h
    local cw, ch = f.close:GetWidth(), f.close:GetHeight()
    local cy = Win.CloseY(f.spec and f.spec.compact)
    h.close:SetSize(cw, ch)
    h.close:SetAttribute("y", cy)
    local tabY = {}
    for i, tab in ipairs(f.tabs or {}) do
        local tw, th = tab:GetWidth(), tab:GetHeight()
        h.tabs[i]:SetSize(tw, th)
        tabY[i] = cy - ch / 2 + th / 2
        h.tabs[i]:SetAttribute("y", tabY[i])
    end
    for _, page in ipairs(Fight.PAGES) do
        local w = ns.Window.PageSize(page)
        local left = w / 2 + Win.CLOSE_X - cw
        h.close:SetAttribute("x-" .. page, left)
        for i = #h.tabs, 1, -1 do
            left = left - Win.TAB_GAP - f.tabs[i]:GetWidth()
            h.tabs[i]:SetAttribute("x-" .. page, left)
        end
    end
end

-- True when two attribute sets hold the same keys and values.
local function sameCast(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Writes a secure attribute only when it differs, and says whether it did.
local function put(b, key, value)
    if b:GetAttribute(key) == value then return false end
    b:SetAttribute(key, value)
    return true
end

-- Cover every chip that shows at the spells page's size with a button that
-- jumps to its section. `max` is how far the list scrolls. A section the list
-- doesn't show right now has no offset, so its chip goes nowhere, as ever.
local function layChips(page, w, max)
    local h, S = Fight.h, ns.Spells
    -- The book may be shut or on a wider page, where other chips fit.
    S.FitChips(page, w)
    for i, chip in ipairs(page.chips) do
        local shown = chip:IsShown()
        local b = h.chips.covers[i]
        if shown then
            if not b then
                b = cover(h.chips, Fight.NAME .. "Chip" .. i, chip, Fight.CHIP)
                SecureHandlerSetFrameRef(b, "list", h.list)
                h.chips.covers[i] = b
            end
            b:SetSize(chip:GetWidth(), chip:GetHeight())
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", h.anchor, "TOP", -w / 2 + chip.spotX, -(Win.HEADER + 1) - S.CHIP_Y)
            local y = S.sectionAt and S.sectionAt[chip.section]
            put(b, "to", y and math.max(0, math.min(max, y)) or nil)
        end
        if b then b:SetShown(shown) end
    end
end

-- The secure tray for the i-th group in the list, made once: `press` is what a
-- click on the group's row clicks.
Fight.trays = {}
local function trayFor(i)
    local h = Fight.h
    local t = Fight.trays[i]
    if t then return t end
    t = CreateFrame("Frame", nil, h.chips, "SecureHandlerBaseTemplate")
    t:SetFrameLevel(h.list:GetFrameLevel() + 20)
    t:EnableMouse(true)   -- a click between two icons never casts the row below
    t:Hide()
    t.casts = {}
    SecureHandlerSetFrameRef(h, "tray" .. i, t)
    local p = CreateFrame("Button", Fight.NAME .. "Group" .. i, h, "SecureHandlerClickTemplate")
    p:RegisterForClicks("AnyUp")
    p:EnableMouse(false)   -- only the row's button clicks it
    p:SetAttribute("_onclick", Fight.OPEN_TRAY)
    p:SetAttribute("i", i)
    SecureHandlerSetFrameRef(p, "h", h)
    t.press = p
    -- What a click on the group's row does. Kept, so an unchanged list writes nothing.
    t.attrs = { type1 = "click", clickbutton1 = p }
    Fight.trays[i] = t
    return t
end

-- A tray button forwards to the visible icon at its place.
local function trayTile(self) return ns.Groups.Tiles()[self.i] end

local function trayButton(t, i)
    local b = t.casts[i]
    if b then return b end
    b = CreateFrame("Button", nil, t, "SecureActionButtonTemplate")
    b.i = i
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetScript("OnEnter", function(self) local v = trayTile(self); if v then ns.Spells.Enter(v) end end)
    b:SetScript("OnLeave", function(self) local v = trayTile(self); if v then ns.Spells.Leave(v) end end)
    b:SetScript("PostClick", function(self, button) local v = trayTile(self); if v then ns.Spells.Modified(v, button) end end)
    -- Casting shuts the tray, as the game's does; linking leaves it open.
    SecureHandlerWrapScript(b, "OnClick", Fight.h, [[ return nil, "cast" ]],
        [[ if self:GetAttribute("type1") and not IsModifiedClick("CHATLINK") then owner:RunAttribute("shuttray") end ]])
    t.casts[i] = b
    return b
end

-- Lays the i-th group's tray out for row `r` (`me`: the self-cast prefix), and
-- returns what a click on the row does.
local function layTray(i, r, view, me)
    local G = ns.Groups
    local t = trayFor(i)
    t.row = r.row
    local members = r.group.members
    local x, y, w, ht, across = G.Spot(r, #members, math.huge)
    if t:GetWidth() ~= w or t:GetHeight() ~= ht then t:SetSize(w, ht) end
    put(t, "x", x)
    put(t, "y", y)
    put(t, "low", G.Limit(view) - ht)
    for n, cell in ipairs(members) do
        local b = trayButton(t, n)
        local tx, ty = G.TileAt(n, across)
        if b.tx ~= tx or b.ty ~= ty then
            b.tx, b.ty = tx, ty
            b:SetSize(G.TILE, G.TILE)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", t, "TOPLEFT", tx, -ty)
        end
        -- Another spec's spell keeps its button, which casts nothing.
        local attrs = ns.Cast.Attributes(cell, me) or {}
        if not sameCast(b.castAttrs, attrs) then Win.SetCast(b, attrs) end
        if not b:IsShown() then b:Show() end
    end
    for n = #members + 1, #t.casts do if t.casts[n]:IsShown() then t.casts[n]:Hide() end end
    return t.attrs
end

-- The secure side opened tray i, or shut the open one (0).
function Fight.TrayMoved(i)
    local t = Fight.trays[i]
    if t and t.row then ns.Groups.Open(t.row) elseif ns.Groups then ns.Groups.Close() end
end

-- Set up cast buttons from Spells.Rows at the spells page's size. Only what
-- changed since the last time is written, so a fight starting on an unchanged
-- list costs almost nothing on its first frame.
local function layList(f)
    local h, S = Fight.h, ns.Spells
    local page = f.pages.spells
    if not (page and S) then return false end
    local w, ht = ns.Window.PageSize("spells")
    local s = page.stack
    local side = s.side or Win.Parts.EDGE
    local view = ht - (Win.HEADER + 1) - S.TOP - S.FOOT
    local list = h.list
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", h.anchor, "TOP", -w / 2 + side, -(Win.HEADER + 1) - S.TOP)
    list:SetSize(w - 2 * side, view)
    local me = ns.Cast.SelfPrefix() or false
    local rows = S.Rows(page, me)
    local changed = false
    local groups = 0
    for i, r in ipairs(rows) do
        if r.group then
            groups = groups + 1
            r.attrs = layTray(groups, r, view, me)
        end
        local made = Fight.casts[i] == nil
        local b = castButton(i)
        if made then changed = true end
        if not sameCast(b.castAttrs, r.attrs) then
            Win.SetCast(b, r.attrs)
            changed = true
        end
        b.row = r.row
        if b:GetWidth() ~= r.w then b:SetWidth(r.w); changed = true end
        if put(b, "x", r.x) then changed = true end
        if put(b, "y", r.y) then changed = true end
        if put(b, "h", r.h) then changed = true end
    end
    for i = #rows + 1, #Fight.casts do
        local b = Fight.casts[i]
        b.row = nil
        if b.castAttrs ~= nil then Win.SetCast(b, nil) end
        if b:IsShown() then b:Hide() end
    end
    local max = math.max(0, (s.height or 0) - view)
    local at = math.max(0, math.min(max, s:Scrolled()))
    if put(list, "n", #rows) then changed = true end
    if put(list, "view", view) then changed = true end
    if put(list, "max", max) then changed = true end
    put(list, "step", Win.Parts.WHEEL)
    if put(list, "at", at) then changed = true end
    -- Nothing moved since the last layout: the buttons already sit where it put them.
    if changed then SecureHandlerExecute(list, [[ self:RunAttribute("lay") ]]) end
    layChips(page, w, max)
    Fight.laid = S.renders
    return true
end

-- Spell changes while the book is shut (a form, a pet, a new rank, a setting)
-- would leave the whole list to be read and every cast button rewritten on the
-- first frame of the next fight. So a moment later, out of combat, the list is
-- laid out ahead, and the pull only checks that nothing changed. The moment
-- starts over with each change, so shifting back and forth is one layout.
Fight.PRELAY = 1

local function prelay()
    if Fight.prelayAgain then
        Fight.prelayAgain = nil
        C_Timer.After(math.max(0.01, Fight.prelayAt - GetTime()), prelay)
        return
    end
    Fight.prelaying = nil
    if Fight.armed or not Fight.On() then return end
    if InCombatLockdown() then return DUI.AfterCombat(Fight.PrelaySoon, "book:prelay") end
    local f = ns.Window and ns.Window.frame
    local S = ns.Spells
    if not (f and S and S.dirty) then return end
    S.Prepare(f)
    if Fight.laid ~= S.renders then layList(f) end
end

function Fight.PrelaySoon()
    if not Fight.On() then return end
    Fight.prelayAt = GetTime() + Fight.PRELAY
    if Fight.prelaying then Fight.prelayAgain = true; return end
    Fight.prelaying = true
    C_Timer.After(Fight.PRELAY, prelay)
end

-- Every key bound to one of the game's book bindings, pointed at a toggle.
local function bindKeys(h, toggle, ...)
    for i = 1, select("#", ...) do
        local key = select(i, ...)
        if type(key) == "string" and key ~= "" then SetOverrideBindingClick(h, true, key, toggle) end
    end
end

-- Runs on PLAYER_REGEN_DISABLED, while protected changes are still allowed.
-- Returns false when the game's book should take over for this fight.
function Fight.Arm()
    if Fight.armed then return true end
    Fight.DropKeys()
    if not Fight.On() then return false end
    local W = ns.Window
    local f = W.frame
    if not f then return false end
    local open = Win.IsOpen(f)
    if open then Win.Feel.Settle(f) else W.Place(f) end
    if not anchorTo(f) then return false end
    -- Lay out the list at the spells page's size, at the window's position.
    if ns.Spells then ns.Spells.Prepare(f) end
    if not layList(f) then return false end
    layHeader(f)
    local h = Fight.h
    local g = W.Game()
    if g and h.game ~= g then
        h.game = g
        SecureHandlerSetFrameRef(h, "game", g)
    end
    h:SetAttribute("open", open)
    h:SetAttribute("page", f.current or "spells")
    SecureHandlerExecute(h, [[ self:RunAttribute("refresh") ]])
    for _, k in ipairs(Fight.KEYS) do bindKeys(h, Fight.TOGGLES[k[2]], GetBindingKey(k[1])) end
    Fight.armed = true
    if ns.Spells then ns.Spells.Freeze(true) end
    return true
end

-- After combat: release the key bindings and hand the list back to the
-- hover caster. The window stays as it is.
function Fight.Disarm()
    if not Fight.armed then return false end
    Fight.armed = false
    local h = Fight.h
    ClearOverrideBindings(h)
    h:SetAttribute("open", false)
    h:SetAttribute("tray", false)
    for _, t in ipairs(Fight.trays) do t:Hide() end
    h.close:Hide()
    for _, t in ipairs(h.tabs) do t:Hide() end
    h.list:Hide()
    h.chips:Hide()
    Fight.point = nil
    if ns.Spells then
        ns.Spells.Freeze(false)
        if ns.Spells.dirty then Fight.PrelaySoon() end   -- changed in the fight, book shut
    end
    return true
end

-- After the fight, a window opened in it has no game book under it. Opening the
-- game's book from here would run it with this addon's taint: it fills its spell
-- slots under that taint, and in the next fight each cooldown update errors
-- (SetCooldown refuses the secret cooldown). So the game's keys stay with this
-- window, on plain buttons now, until it closes or the game's book shows.
Fight.AFTER = { spells = Fight.NAME .. "AfterSpells", talents = Fight.NAME .. "AfterTalents",
    close = Fight.NAME .. "AfterClose" }

function Fight.AfterKey(page)
    local W = ns.Window
    local f = W.frame
    if page == "close" or (Win.IsOpen(f) and f.current == page) then W.Close() else W.Open(page) end
end

function Fight.KeepKeys()
    if InCombatLockdown() then return end
    local o = Fight.after
    if not o then
        o = CreateFrame("Frame")
        Fight.after = o
        for page, name in pairs(Fight.AFTER) do
            local b = CreateFrame("Button", name, o)
            b:SetScript("OnClick", function() Fight.AfterKey(page) end)
        end
    end
    ClearOverrideBindings(o)
    for _, k in ipairs(Fight.KEYS) do
        for _, key in ipairs({ GetBindingKey(k[1]) }) do
            if type(key) == "string" and key ~= "" then SetOverrideBindingClick(o, false, key, Fight.AFTER[k[2]]) end
        end
    end
    for _, key in ipairs({ GetBindingKey("TOGGLEGAMEMENU") }) do
        if type(key) == "string" and key ~= "" then SetOverrideBindingClick(o, false, key, Fight.AFTER.close) end
    end
    Fight.kept = true
end

function Fight.DropKeys()
    if not Fight.kept then return end
    if InCombatLockdown() then return DUI.AfterCombat(Fight.DropKeys, "book:keys") end
    Fight.kept = false
    ClearOverrideBindings(Fight.after)
end

-- In combat the window opens where the layer is pinned. Returns false when
-- not armed.
function Fight.Place(f)
    local p = Fight.armed and Fight.point
    if not p then return false end
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, p[1], p[2], p[3])
    return true
end

-- After a secure toggle, sync the window to the layer's state.
function Fight.Follow()
    local W = ns.Window
    local f = W.frame
    local h = Fight.h
    if h:GetAttribute("open") then
        local page = h:GetAttribute("page") or "spells"
        if not (Win.IsOpen(f) and f.current == page) then W.Open(page) end
    else
        W.Close()
    end
end

-- The secure list scrolled; scroll the visible list to match.
function Fight.Scrolled(at)
    if ns.Spells then ns.Spells.ScrollTo(at) end
end
