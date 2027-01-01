-- The character window: header (name, level, tabs, close) and a page host.
-- It's anchored to the parked game window, so it opens in the game's usual
-- panel spot. Follow.lua decides when it opens and closes.
--
-- Also the module wiring: build, settings and events. Events are registered
-- only while open and batched to one update per frame.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
local L = DUI.L
local Style = DUI.Style

local Window = {}
ns.Window = Window

Window.NAME = "DaylightUICharacter"
-- Header metrics, from Win.Header.
Window.HEADER = DUI.Win.HEADER
Window.W, Window.W_ICONS, Window.H = 1000, 780, 580 + Window.HEADER
if DUI.IS_RETAIL then Window.W, Window.W_ICONS, Window.H = 1164, 864, 720 end   -- room for what its gear rows say
Window.EDGE = DUI.Win.EDGE
Window.TAB_MIN = 30
Window.WHITE = "Interface\\Buttons\\WHITE8X8"

-- Pages built on WoW: Forever's own systems (pet loyalty, skill lines, PvP ranks,
-- its statistics page): never made on retail.
Window.FOREVER_ONLY = { pet = true, skills = true, pvp = true, statistics = true }

-- Pages in tab order, with the game's frame for each (its
-- CharacterFrame.activeSubframe value). Pet has none: the game shows the pet as
-- a side tab inside its Character page, so the game's window stays where it was.
DUI.WithLanguage(function()
    Window.PAGES = {
        { id = "character", label = L["Character"], frame = "PaperDollFrame" },
        { id = "pet", label = L["Pet"] },
        { id = "reputation", label = L["Reputation"], frame = "ReputationFrame" },
        { id = "skills", label = L["Skills"], frame = "SkillsFrame" },
        { id = "pvp", label = L["PvP"], frame = "PVPRankFrame" },
        { id = "currency", label = L["Currency"], frame = "TokenFrame" },
        { id = "statistics", label = L["Statistics"], frame = "StatisticsFrame" },
    }
    -- Retail's window has three pages; the others are WoW: Forever's.
    if DUI.IS_RETAIL then
        local kept = {}
        for _, p in ipairs(Window.PAGES) do
            if not Window.FOREVER_ONLY[p.id] then kept[#kept + 1] = p end
        end
        Window.PAGES = kept
    end
end)

Window.EVENTS = { "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "UPDATE_INVENTORY_DURABILITY", "UNIT_STATS",
    "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER", "UNIT_ATTACK_SPEED", "UNIT_DAMAGE", "UNIT_RANGEDDAMAGE",
    "UNIT_RESISTANCES", "COMBAT_RATING_UPDATE", "PLAYER_LEVEL_UP", "KNOWN_TITLES_UPDATE", "UNIT_NAME_UPDATE", "EQUIPMENT_SETS_CHANGED",
    "CURSOR_CHANGED", "CURRENT_SPELL_CAST_CHANGED", "UNIT_MODEL_CHANGED", "GET_ITEM_INFO_RECEIVED", "PLAYER_REGEN_ENABLED",
    "PLAYER_REGEN_DISABLED", "PLAYER_MOUNT_DISPLAY_CHANGED",   -- mounting changes movement speed
    "UNIT_MAXHEALTH", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_SPELL_HASTE", "SPELL_POWER_CHANGED",
    "PLAYER_AVG_ITEM_LEVEL_UPDATE",   -- your average can come a moment after the gear did
    "ENCHANT_SPELL_COMPLETED" }   -- the enchant flash

-- These move a stat with no stat event of their own (a buff's crit, a talent
-- point, weapon skill), as on the game's sheet. Buffs change often in a fight,
-- so they redraw only the open page's stats, at most once a frame.
Window.STAT_EVENTS = { UNIT_AURA = true, UNIT_ATTACK = true, CHARACTER_POINTS_CHANGED = true,
    PLAYER_TALENT_UPDATE = true, PLAYER_DAMAGE_DONE_MODS = true, SPEED_UPDATE = true }
-- Events of Window.EVENTS that only move numbers in the stats: gear, footer and
-- model stay as they are on the Character page. Another page that listens to one
-- (your pet's) is still filled whole.
Window.ONLY_STATS = { UNIT_STATS = true, UNIT_ATTACK_POWER = true, UNIT_RANGED_ATTACK_POWER = true, UNIT_ATTACK_SPEED = true,
    UNIT_DAMAGE = true, UNIT_RANGEDDAMAGE = true, UNIT_RESISTANCES = true, COMBAT_RATING_UPDATE = true, UNIT_MAXHEALTH = true,
    UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true, UNIT_SPELL_HASTE = true, SPELL_POWER_CHANGED = true }
-- Retail's own stats and a spec change, from its sheet's event list.
if DUI.IS_RETAIL then
    for _, e in ipairs({ "MASTERY_UPDATE", "LIFESTEAL_UPDATE", "AVOIDANCE_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED",
        "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" }) do
        Window.STAT_EVENTS[e] = true
    end
    for _, e in ipairs({ "WEEKLY_REWARDS_UPDATE", "CHALLENGE_MODE_MAPS_UPDATE", "CURRENCY_DISPLAY_UPDATE" }) do
        Window.EVENTS[#Window.EVENTS + 1] = e
    end
end

-- id -> page definition.
Window.pages = {}

function ns.Setting(key) return ns.module and ns.module.db and ns.module.db[key] end

function Window.Register(id, def)
    if DUI.IS_RETAIL and Window.FOREVER_ONLY[id] then return end
    Window.pages[id] = def
end
function Window.HasPage(id) return Window.pages[id] ~= nil end
function Window.Width()
    return (ns.Setting("names") == false and Window.W_ICONS or Window.W) + (Window.extra or 0)
end

function Window.PageInfo(id)
    for _, p in ipairs(Window.PAGES) do if p.id == id then return p end end
end

-- A tab shows only for pages this character has.
function Window.TabShown(id)
    local def = Window.pages[id]
    if not def then return false end
    if def.Available then return def.Available() == true end
    return not ns.Follow or ns.Follow.Available(id)
end

local function sound(key)
    local id = SOUNDKIT and SOUNDKIT[key]
    if id and type(PlaySound) == "function" then DUI.SafeCall(PlaySound, id) end
end

-- The dragged position, saved per profile in the module's `spot` (Window.spot,
-- created in Window.Build).
local function spot() return Window.spot and Window.spot.Get() end

-- Saved on drag. Nothing else needs refreshing.
function Window.SaveSpot(x, y) Window.spot.Save(x, y) end

-- Right-click the header (or /dui reset) to return to the game's spot. The
-- window holds the game's slot buttons, so it only moves out of combat. Opening
-- doesn't re-place it, so a closed window is moved now too.
function Window.ResetSpot()
    if not (Window.spot and Window.spot.Reset()) then return end
    if ns.window and not Window.IsOpen() then
        DUI.AfterCombat(function() Window.Place(ns.window) end, "characterPlace")
    end
end

-- The dragged spot, else the game's left panel spot via the parked window.
function Window.Place(f)
    local s = spot()
    if s then return DUI.Win.PlaceTop(f, s[1], s[2]) end
    f:ClearAllPoints()
    if type(CharacterFrame) == "table" then
        f:SetPoint("TOPLEFT", CharacterFrame, "TOPLEFT", 0, 0)
    else
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
    end
end

local function tabButton(f, page)
    local b = DUI.Widgets.Tab(f, page.label, { size = DUI.Win.TAB_SIZE,
        paintLine = function(t) ns.Colors.Tab(t, 1) end })
    b.id = page.id
    b:SetScript("OnClick", function(self) if ns.Follow then ns.Follow.Select(self.id) end end)
    return b
end

function Window.BuildHeader(f)
    -- Title is your name, the sub line is your level. The X closes through Follow.Close.
    DUI.Win.Header(f, { onClose = function() if ns.Follow then ns.Follow.Close() else Window.Close() end end })
    DUI.Win.GameClose(f, function()
        local g = ns.Follow and ns.Follow.parked and ns.Follow.Game()
        return g and g:IsShown() and g or nil
    end)
    f.nameText = f.title
    -- Left of the X, and the tabs line up from it: the game's own window instead.
    if ns.swap then ns.swap.Icon(f) end
    -- Clicking your name opens the title menu. PaintHeader sizes it to the name.
    f.nameButton = CreateFrame("Button", nil, f)
    f.nameButton:SetPoint("TOPLEFT", f.nameText, "TOPLEFT", 0, 0)
    f.nameButton:SetPoint("BOTTOMLEFT", f.nameText, "BOTTOMLEFT", 0, 0)
    f.nameButton:SetWidth(1)
    f.nameButton:SetScript("OnClick", function(self) if ns.Menus then ns.Menus.Titles(self) end end)

    f.tabs = {}
    for _, p in ipairs(Window.PAGES) do f.tabs[#f.tabs + 1] = tabButton(f, p) end
    -- The tabs are laid out here, so a change to the header's icons comes here too.
    f.onHeaderRoom = function() if ns.window == f then Window.LayoutTabs() end end
end

-- Lays out visible tabs right to left from the X.
function Window.LayoutTabs()
    local f = ns.window
    local right = f.headerRight or f.close
    local gap = DUI.Win.TAB_GAP
    local used = 0
    for i = #f.tabs, 1, -1 do
        local b = f.tabs[i]
        local on = Window.TabShown(b.id)
        b:SetShown(on)
        if on then
            b.FitWidth(4, Window.TAB_MIN)
            b:ClearAllPoints()
            b:SetPoint("RIGHT", right, "LEFT", -gap, 0)
            right = b
            used = used + (b:GetWidth() or 0) + gap
        end
    end
    -- Keep the name and level line clear of the tabs.
    if right ~= (f.headerRight or f.close) then
        f.title:SetPoint("RIGHT", right, "LEFT", -gap, 0)
        f.sub:SetPoint("RIGHT", right, "LEFT", -gap, 0)
    end
    Window.FitHeader(used)
end

-- The name and level keep at least NAME_ROOM beside the tabs. More tabs than
-- the window was drawn for (a pet, a longer translation, a page another addon
-- adds) widen the window instead of squeezing your name down to one letter.
-- The window holds the game's slot buttons, so its size only changes out of combat.
Window.NAME_ROOM = 170
Window.extra = 0
-- A tab that measures differently each time would lay the window out forever: the
-- game froze and the window never opened.
Window.FIT_PASSES = 3
local fitting = false
function Window.FitHeader(used)
    local f = ns.window
    local need = Window.EDGE + Window.NAME_ROOM + used + 40 + (f.headerRoom or 0)
    local base = ns.Setting("names") == false and Window.W_ICONS or Window.W
    Window.wantExtra = math.max(0, math.ceil(need - base))
    if Window.wantExtra == Window.extra then return end
    -- Laying out again measures the tabs again, and this is already doing that.
    if fitting then return end
    DUI.AfterCombat(function()
        fitting = true
        DUI.SafeCall(function()
            for _ = 1, Window.FIT_PASSES do
                if Window.wantExtra == Window.extra then return end
                Window.extra = Window.wantExtra
                Window.Apply()
            end
        end)
        fitting = false
    end, "characterWidth")
end

-- Highlights the selected tab with its underline, in the color picked in options.
function Window.PaintTabs()
    local f = ns.window
    if not f then return end
    for _, b in ipairs(f.tabs) do b.Pick(b.id == f.current, true) end
end

-- Your spec's id, or nil before you've picked one.
local function ownSpec()
    local S = C_SpecializationInfo
    if type(S) ~= "table" or type(S.GetSpecialization) ~= "function" or type(S.GetSpecializationInfo) ~= "function" then return nil end
    local index = S.GetSpecialization()
    if DUI.IsSecret(index) or type(index) ~= "number" then return nil end
    return (S.GetSpecializationInfo(index))
end

function Window.PaintHeader()
    local f = ns.window
    local className, token = UnitClass("player")
    local name = DUI.UnitName("player", "character") or ""   -- first and last name, per its own setting
    f.nameText:SetText(ns.Menus and ns.Menus.WithTitle(name) or name)
    if token then f.nameText:SetTextColor(Style.ClassColor(token)) else Style.InkText(f.nameText, "VALUE") end
    local w = f.nameText:GetStringWidth()
    f.nameButton:SetWidth(type(w) == "number" and math.max(1, w) or 1)
    local race = UnitRace and UnitRace("player") or ""
    local class = className and ns.Colors.Wrap(className, Style.ClassColor(token)) or ""
    if DUI.IS_RETAIL then class = ns.Colors.SpecAndClass(ownSpec(), "player", class) end
    Window.level = UnitLevel("player")
    f.sub:SetText(string.format(L["Level %s %s %s"], ns.Colors.Wrap(tostring(Window.level or 1), Style.Pop()), race or "", class))
end

-- Builds a page's frame on first use.
function Window.EnsurePage(id)
    local f, def = ns.window, Window.pages[id]
    if not (f and def) then return nil end
    local page = f.pages[id]
    if not page then
        page = CreateFrame("Frame", nil, f.host)
        page:SetAllPoints(f.host)
        page:Hide()
        f.pages[id] = page
        def.Build(page)
        if def.Place then def.Place(page) end
    end
    return page
end

-- force: the window is opening, so animate the page in even if it's already current.
function Window.ShowPage(id, force)
    local f = ns.window
    if not f then return end
    if not Window.pages[id] then id = "character" end
    local def = Window.pages[id]
    if not def then return end
    local page = Window.EnsurePage(id)
    if f.current == id and page:IsShown() and not force then return end
    local old = f.current and f.pages[f.current]
    if old and old ~= page then old:Hide() end
    f.current = id
    if id ~= "character" and ns.Sets then ns.Sets.Close() end   -- the sets panel belongs to the Character page
    page:Show()
    Window.PaintTabs()
    if def.Open then def.Open(page) end
    if def.Refresh and not Window.showing then def.Refresh(page) end
    -- Switching tabs while open: the page rises in, the header stays put.
    if Window.IsOpen() and old and old ~= page then Window.PageIn(page, 0) end
end

-- Open and close motion from the window kit (Feel), stepped by hand. Never use
-- an alpha animation group here: the client applies an ancestor's alpha
-- animation over a 3D model's own alpha and leaves the model invisible.
-- Moving the window by its anchor carries the model along.
local function Feel() return DUI.Win.Feel end

-- A page coming into view. The header stays and the page's pieces lift in.
function Window.PageIn(page, base)
    page:SetAlpha(1)
    Feel().Stagger(Feel().Pieces(page), base)
end

-- Counts as closed as soon as the fade out starts.
function Window.IsOpen()
    local f = ns.window
    return f ~= nil and Feel().IsOpen(f)
end

function Window.Open(id)
    local f = ns.window
    if not f then return end
    local opening = not Window.IsOpen()
    -- An addon that made its pop-up after the slots were lent (a late load).
    if opening and ns.Slots then ns.Slots.GuestsToUs() end
    Window.LayoutTabs()
    -- A hidden window fills its page as it shows (OnShow), not here as well:
    -- filling it twice in one frame made opening stutter.
    local showing = opening and not f:IsShown()
    Window.showing = showing
    Window.ShowPage(id, opening)
    Window.showing = nil
    if opening then
        sound("IG_CHARACTER_INFO_OPEN")
        local filled = Window.filled
        Feel().Open(f)   -- reopened mid-fade, so it comes back from there
        if showing and Window.filled == filled then Window.Refresh(true) end
        local page = f.current and f.pages[f.current]
        if page then Window.PageIn(page, Feel().HEAD) end
    end
end

function Window.Close()
    local f = ns.window
    if not (f and Window.IsOpen()) then return end
    sound("IG_CHARACTER_INFO_CLOSE")
    Feel().Close(f)
end

-- At most once a frame, unless `now`.
local pending = false
function Window.Refresh(now)
    local f = ns.window
    if not f then return end
    if not now then
        if pending then return end
        pending = true
        C_Timer.After(0, function()
            pending = false
            Window.Refresh(true)
        end)
        return
    end
    Window.filled = (Window.filled or 0) + 1
    Window.PaintHeader()
    local def = f.current and Window.pages[f.current]
    local page = f.current and f.pages[f.current]
    if def and def.Refresh and page then def.Refresh(page) end
end

-- Skipped when a whole refresh runs in the same frame, since that draws the stats too.
local statsPending, filledThen = false, nil
function Window.RefreshStats()
    filledThen = Window.filled
    if statsPending then return end
    statsPending = true
    C_Timer.After(0, function()
        statsPending = false
        if pending or Window.filled ~= filledThen then return end
        local f = ns.window
        local def = f and f.current and Window.pages[f.current]
        local page = def and f.pages[f.current]
        if not (page and f:IsShown() and def.RefreshStats) then return end
        -- A level can count a moment after its event: the header and the gear follow it.
        if UnitLevel("player") ~= Window.level then return Window.Refresh(true) end
        def.RefreshStats(page)
    end)
end

-- The cursor changes on every unit or object the mouse passes over. Only
-- picking up or dropping an item triggers a full refresh, since it can change
-- bags and the ammo count. Swapping the held item only re-lights matching slots.
local held
local function holding() return type(CursorHasItem) == "function" and CursorHasItem() == true end
function Window.OnCursor()
    local f = ns.window
    local now = holding()
    if now ~= held then
        held = now
        return Window.Refresh()
    end
    if now and f.current == "character" and ns.Slots then ns.Slots.Holding() end
end

-- The Character page listens to Window.EVENTS (gear, stats, model). Other pages
-- only get their own `events`. These go to every page: level for the header,
-- and combat start/end for what locks.
Window.SHARED = { PLAYER_LEVEL_UP = true, UNIT_NAME_UPDATE = true, PLAYER_REGEN_ENABLED = true, PLAYER_REGEN_DISABLED = true }
local NO_EVENTS = {}

-- Unit events some page also wants for your pet (its `petEvents`).
local function forPet(event)
    for _, def in pairs(Window.pages) do
        for _, e in ipairs(def.petEvents or NO_EVENTS) do if e == event then return true end end
    end
    return false
end

-- On UNIT_PET the Pet tab shows or hides, and the window leaves the Pet page
-- if there's no pet left.
function Window.PetChanged()
    local f = ns.window
    if not f then return end
    Window.LayoutTabs()
    if f.current == "pet" and not Window.TabShown("pet") then Window.ShowPage("character") end
end
function Window.Wants(id, event)
    if id == "character" or Window.SHARED[event] then return true end
    local def = Window.pages[id]
    for _, e in ipairs(def and def.events or NO_EVENTS) do
        if e == event then return true end
    end
    for _, e in ipairs(def and def.petEvents or NO_EVENTS) do
        if e == event then return true end
    end
    return false
end

function Window.OnEvent(_, event, ...)
    local f = ns.window
    local unit = ...
    if string.sub(event, 1, 5) == "UNIT_" and unit ~= "player" then
        -- Pet events only go to the page that asked, while it's open. Otherwise
        -- the Character page would rebuild your model on UNIT_MODEL_CHANGED.
        if unit ~= "pet" or not forPet(event) then return end
        local def = f.current and Window.pages[f.current]
        if not (def and def.petEvents) then return end
    end
    if event == "UNIT_PET" then Window.PetChanged() end
    if event == "CURSOR_CHANGED" then
        if f.current == "character" then return Window.OnCursor() end
        held = holding()   -- tracked for when the page comes back
        return
    end
    -- Fires on every cast, so only re-light the slots. No full refresh.
    if event == "CURRENT_SPELL_CAST_CHANGED" then
        if f.current == "character" and ns.Slots then ns.Slots.Holding() end
        DUI.Pad.Refresh(f)   -- A's hint follows a spell starting or stopping its wait for an item
        return
    end
    if event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" then Window.PaintHeader() end   -- the header names your spec on retail
    if Window.STAT_EVENTS[event] then return Window.RefreshStats() end
    if not Window.Wants(f.current, event) then return end
    local def = f.current and Window.pages[f.current]
    if def and def.OnEvent then def.OnEvent(f.pages[f.current], event, ...) end
    if Window.ONLY_STATS[event] and f.current == "character" and def and def.RefreshStats then return Window.RefreshStats() end
    Window.Refresh()
end

-- Unit events are registered for you and, for petEvents, your pet only.
local function register(f, e)
    if string.sub(e, 1, 5) == "UNIT_" then
        if forPet(e) then return pcall(f.RegisterUnitEvent, f, e, "player", "pet") end
        pcall(f.RegisterUnitEvent, f, e, "player")
    else
        pcall(f.RegisterEvent, f, e)
    end
end

local function listen(f)
    held = holding()   -- the opening refresh shows it
    for _, e in ipairs(Window.EVENTS) do register(f, e) end
    for e in pairs(Window.STAT_EVENTS) do register(f, e) end
    for _, def in pairs(Window.pages) do
        for _, e in ipairs(def.events or {}) do register(f, e) end
        for _, e in ipairs(def.petEvents or {}) do register(f, e) end
    end
end

-- The scale from the options, or the biggest that still fits the screen: retail's
-- window is nearly as tall as the UI on a small one.
Window.SCREEN_EDGE = 8
function Window.Scale()
    local own = DUI.Win.Scale(ns.Setting("scale"))
    if not DUI.IS_RETAIL then return own end
    local w, h = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    if w <= 0 or h <= 0 then return own end
    return math.min(own, (w - Window.SCREEN_EDGE) / Window.Width(), (h - Window.SCREEN_EDGE) / Window.H)
end

-- Applies size, scale and position, re-lays out every page and reports the width to the game.
function Window.Apply()
    local f = ns.window
    if not f then return end
    f:SetSize(Window.Width(), Window.H)
    f:SetScale(Window.Scale())
    DUI.Win.Repaint(f)
    Window.Place(f)
    for id, page in pairs(f.pages) do
        local def = Window.pages[id]
        if def.Place then def.Place(page) end
    end
    Window.LayoutTabs()
    Window.PaintTabs()
    if f:IsShown() then Window.Refresh() end
end

function Window.Build(mod)
    ns.module = mod
    if ns.window then return ns.window end
    local f = CreateFrame("Frame", Window.NAME, UIParent)
    ns.window = f
    Window.spot = DUI.Win.Spot(f, function() return ns.module and ns.module.db end, function(w) Window.Place(w) end)
    DUI.Win.WheelScale(f, function() return ns.Setting("scale") end,
        function(v) DUI:Set("Character", "scale", v) end)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    if DUI.IS_RETAIL then f:SetClampedToScreen(true) end   -- the game's spot is too low for it on a small screen
    f.room = true   -- other open windows glide aside for it (Win.Room)
    f:EnableMouse(true)
    f:Hide()
    Style.Shell(f, { window = "Character" })
    Window.BuildHeader(f)
    DUI.Win.Drag(f, { save = Window.SaveSpot, reset = Window.ResetSpot })
    DUI.Movers.onResetAll[#DUI.Movers.onResetAll + 1] = Window.ResetSpot   -- /dui reset
    f.host = CreateFrame("Frame", nil, f)
    f.host:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -Window.HEADER)
    f.host:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.pages = {}
    f:SetScript("OnShow", function(self)
        listen(self)
        Window.Refresh(true)
    end)
    f:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        DUI.Fire("CharacterWindowClosed")
    end)
    f:SetScript("OnEvent", Window.OnEvent)
    DUI.Pad.Follow(f, function() f.close:Click() end)   -- after the scripts, since it hooks them
    if ns.CharacterPage then ns.CharacterPage.PadSetup(f) end
    -- Motion goes through Window.Open/Close. Escape closes the game's window
    -- and this one follows.
    if ns.Slots then ns.Slots.Hook() end
    Window.Apply()
    -- Built at login so the slot buttons are borrowed before any combat.
    Window.EnsurePage("character")
    if ns.Follow then ns.Follow.Start() end
    return f
end
