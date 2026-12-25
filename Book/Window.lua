-- Spellbook and talents window.
-- The game's PlayerSpellsFrame stays alive but held aside out of sight
-- (Win.Follow). The game still decides when it opens and closes (keys, micro
-- menu, Escape, loading screens, other addons) and its own scripts and
-- EventRegistry events still run; this window just shows in its place.
--
-- With fightBook on (Fight.lua), a secure layer takes over in combat for
-- casting, scrolling, tabs and closing, and gets the keys. While it holds the
-- book (Fight.Holds), the game frame's show/hide is ignored. After combat an
-- open window gets the game frame reopened underneath, so the game's keys
-- close both again.
--
-- With fightBook off, or with the controller UI, the game's own book is used
-- in combat (it's the only one that allows dragging spells). On
-- PLAYER_REGEN_DISABLED, just before lockdown, the hidden game frame is
-- unparked so the keys open it, and it's parked again once closed after
-- combat. A window already open when combat starts stays until closed.
--
-- Inspecting someone else's talents and the spec tab are left to the game's
-- frame; this window only covers your own spells and talents.
--
-- The player can pick the game's own book instead (Win.Swap, the "enabled"
-- setting): the game's frame is then never parked, and the two trade places at
-- once, out of combat.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L
local Win = DUI.Win

local Book = {}
ns.Window = Book

Book.NAME = "DaylightUIBook"
Book.SIZE = { spells = { 600, 600 }, talents = { 720, 563 }, training = { 600, 600 } }
Book.TOP = -104   -- fallback when there's no game frame to read: the game's center panel spot

-- Fallback class icons from the core media, used when the UnitFrames module
-- isn't loaded to report the chosen icon style.
Book.ICONS = { WARRIOR = "warrior.tga", PALADIN = "paladin.tga", HUNTER = "hunter.tga", ROGUE = "rogue.tga",
    PRIEST = "priest.tga", SHAMAN = "shaman.tga", MAGE = "mage.tga", WARLOCK = "warlock.tga", DRUID = "druid.tga",
    DEATHKNIGHT = "deathknight.tga", MONK = "monk.tga", DEMONHUNTER = "demonhunter.tga", EVOKER = "evoker.tga" }

function ns.Setting(key) return ns.module and ns.module.db and ns.module.db[key] end

function Book.Game()
    local g = _G.PlayerSpellsFrame
    return type(g) == "table" and g or nil
end

-- Map the game's tab id to a page. nil for tabs this window doesn't cover (spec).
function Book.PageOf(tabID)
    if tabID == nil then return nil end
    local g = Book.Game()
    if tabID == ((g and g.spellBookTabID) or 3) then return "spells" end
    if tabID == ((g and g.talentTabID) or 2) then return "talents" end
    return nil
end

-- True when the game frame shows your own spells or talents, i.e. not an
-- inspected tree and not the spec tab.
function Book.Ours(g)
    if type(g.IsInspecting) == "function" and g:IsInspecting() then return false end
    if DUI.IS_RETAIL and ns.RetailSpells.NeedsGame() then return false end
    return Book.PageOf(type(g.GetTab) == "function" and g:GetTab() or nil) ~= nil
end

-- ---------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------

local function header(f, page)
    local title = page == "talents" and (TALENTS or L["Talents"])
        or page == "training" and L["Training"] or (SPELLBOOK or L["Spellbook"])
    local className, token
    if type(UnitClass) == "function" then className, token = UnitClass("player") end
    if DUI.IS_RETAIL and type(className) == "string" then
        className = Win.Parts.Hex({ DUI.Style.ClassTextColor(token) }) .. className .. "|r"
    end
    local level = Book.level or (type(UnitLevel) == "function" and UnitLevel("player")) or nil
    local sub = (type(className) == "string" and type(level) == "number") and string.format(L["%s · Level %d"], className, level) or ""
    Win.SetTitle(f, title, nil, sub)
end

-- Use the class icon style picked in the unit frame settings (DUI.ClassIcon),
-- else the fallback set.
local function classIcon(f)
    local _, token = UnitClass("player")
    local file, l, r, t, b
    if type(token) == "string" then
        if DUI.ClassIcon then file, l, r, t, b = DUI.ClassIcon(token, "player") end
        if not file and Book.ICONS[token] then
            file, l, r, t, b = DUI.MEDIA .. "class\\" .. Book.ICONS[token], 0, 1, 0, 1
        end
    end
    if file then
        f.portrait:SetTexture(file)
        f.portrait:SetTexCoord(l, r, t, b)
    end
    f.portrait:SetShown(file and true or false)
    f.portraitRim:SetShown(file and true or false)
end

-- The dragged position (saved per profile through Win.Spot), else centered
-- under the top of where the game would open its frame. The game frame's
-- position is read once on open, never anchored to, since it's protected.
local function spot() return Book.spot and Book.spot.Get() end

-- Retail's talents are wider, and shrink on a screen they wouldn't fit on.
function Book.Base(id)
    if DUI.IS_RETAIL and id == "talents" then return ns.RetailPage.Size() end
    local s = Book.SIZE[id] or Book.SIZE.spells
    return s[1], s[2]
end

local function place(f)
    if ns.Fight and ns.Fight.Place(f) then return end   -- in combat, follow the secure layer
    local s = spot()
    if s then return Win.PlaceTop(f, s[1], s[2]) end
    local g = Book.Game()
    local x, y
    if g then x, y = Win.Followers.Home(g) end
    f:ClearAllPoints()
    if x then
        local s = f:GetScale()
        f:SetPoint("TOP", UIParent, "TOPLEFT", (x + g:GetWidth() * g:GetScale() / 2) / s, y / s)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, Book.TOP)
    end
end
Book.Place = place

-- Switches this window's page only; the game frame keeps its own tab.
function Book.Show(page)
    local f = Book.frame
    page = page or "spells"
    Win.PickTab(f, page)
    header(f, page)
    if f.defs[page] then f.defs[page].w, f.defs[page].h = Book.Base(page) end
    Win.ShowPage(f, page)
    if Book.follow then Win.Followers.WriteWidth(Book.follow) end
end

function Book.Open(page)
    local f = Book.frame
    if Win.IsOpen(f) then return Book.Show(page) end
    if ns.Talents then ns.Talents.group = nil end   -- open talents on the active set, like the game
    place(f)
    classIcon(f)
    Book.Show(page)
    Win.Open(f)
end

-- A hovered row that hides never gets OnLeave, so hide the cast button
-- here and let Win.Shut drop the tooltip. Otherwise the spell tooltip
-- stayed on screen.
local function shut(f)
    if ns.Cast then ns.Cast.Hide() end
    Win.Shut(f)
end

-- Close this window now and the game's frame with it (Win.HideGame). The game's
-- frame is protected, so in a fight that part waits.
function Book.Close()
    local f = Book.frame
    if not f then return end
    shut(f)
    local g = Book.Game()
    if not (g and g:IsShown()) then return end
    if InCombatLockdown() then
        DUI.AfterCombat(function()
            local now = Book.Game()
            if now and now:IsShown() and not Win.IsOpen(Book.frame) then Win.HideGame(now) end
        end, "book:close")
        return
    end
    Win.HideGame(g)
end

-- Hand an inspected tree or the spec tab over to the game's window (on retail its
-- book too, for a glyph or the game's click casting).
local function lend()
    if Win.IsOpen(Book.frame) then shut(Book.frame) end
    if Win.Followers.Lend(Book.follow, "book") then return end
    DUI.AfterCombat(function()
        local g = Book.Game()
        if g and g:IsShown() and not Book.Ours(g) then Win.Followers.Lend(Book.follow, "book") end
    end, "book:lend")
end

-- Retail's War Mode can only be switched on the game's own page: show that one
-- for a while. The link on it, or closing it, brings this one back.
function Book.Lend()
    if InCombatLockdown() then
        if UIErrorsFrame then UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT or L["Not in combat."]) end
        return
    end
    local g = Book.Game()
    if not (Book.follow and g and g:IsShown()) then return end
    Book.handed = true
    lend()
    if Book.swap then Book.swap.Paint() end
end

-- Win.Follow callback: the game frame was shown or hidden.
function Book.Changed(_, shown)
    local f = Book.frame
    if ns.Fight and ns.Fight.Holds() then return end   -- the secure layer is in charge
    if not shown then
        Book.minimizedFrom, Book.handed = nil, nil
        if Win.IsOpen(f) then shut(f) end
        return
    end
    local g = Book.Game()
    if not g then return end
    if ns.Fight then ns.Fight.DropKeys() end   -- its own keys close it again
    if not Book.Ours(g) then return lend() end
    Book.Open(Book.PageNow(g))
end

-- The page the game's book stands for. With another panel open (the world map) the
-- game shows its book minimized, and since only the spellbook tab can be minimized
-- it turns from talents to the spellbook in the same call. Daylight UI's window
-- never minimizes, so it keeps the talents that were asked for.
function Book.PageNow(g, tabID)
    local page = Book.PageOf(tabID or g:GetTab())
    if page == "spells" and Book.minimizedFrom and g.isMinimized == true then return Book.minimizedFrom end
    return page
end

-- The game switched tabs, from a key press or an inspect.
function Book.OnTabSet(_, _, tabID)
    local g, t = Book.Game(), GetTime()
    local last = Book.lastTab
    Book.lastTab = { id = tabID, at = t }
    if g and tabID == g.spellBookTabID and g.isMinimized == true and last and last.at == t
        and Book.PageOf(last.id) == "talents" then
        Book.minimizedFrom = "talents"
    else
        Book.minimizedFrom = nil
    end
    if ns.Fight and ns.Fight.Holds() then return end
    if not (Book.follow and Win.Followers.Shown(Book.follow, "book")) then return end
    if g and not Book.Ours(g) then return lend() end
    local page = g and Book.PageNow(g, tabID) or Book.PageOf(tabID)
    if not page then return end
    if not Win.IsOpen(Book.frame) then return Book.Open(page) end   -- closed by its X in combat while the game frame stayed up
    if page ~= Book.frame.current then Book.Show(page) end
end

-- A glyph was used, or the game's click casting window came up, while this window
-- is open.
function Book.GameNeeded()
    if ns.Fight and ns.Fight.Holds() then return end
    local g = Book.Game()
    if not (Book.follow and g and g:IsShown() and Win.IsOpen(Book.frame)) or Book.Ours(g) then return end
    lend()
end

-- Shift-P (the game's pet book key) turns the game's book to its Pet category,
-- and the game's book reopens on whatever category it last showed. Daylight UI's
-- list holds every category at once, so it jumps to the pet spells whenever the
-- game's book turns to them. Only read: the game's own frame keeps its state.
function Book.PetCategory()
    local g = Book.Game()
    local sb = g and g.SpellBookFrame
    local cats = type(PlayerSpellsUtil) == "table" and PlayerSpellsUtil.SpellBookCategories
    if type(sb) ~= "table" or type(sb.IsCategoryActive) ~= "function" or type(cats) ~= "table" or not cats.Pet then
        return false
    end
    return sb:IsCategoryActive(cats.Pet) == true
end

function Book.FollowCategory()
    local pet = Book.PetCategory()
    local was = Book.onPet
    Book.onPet = pet
    if pet and not was and ns.Spells then ns.Spells.JumpPet() end
end

-- The game's book keeps its own panel layout (its width and area). Daylight UI
-- never writes them: an attribute keeps the taint of whoever wrote it, and the
-- game's next opening or closing of the book then ran tainted (blocked action
-- bar grids, secret cooldowns refused on its spell slots).

-- Arm the secure layer, or hand the game its book for this fight.
function Book.FightStarts()
    if ns.Fight and ns.Fight.Arm() then return end
    if Book.follow then Win.Followers.Unpark(Book.follow, "book") end
end

-- A window opened in combat by the secure keys has no game frame behind it.
-- The game's keys and Escape stay with it (Fight.KeepKeys) until it closes:
-- opening the game's book from here would taint it.
function Book.FightEnds()
    if not (ns.Fight and ns.Fight.Disarm()) then return end
    local f, g = Book.frame, Book.Game()
    if not Win.IsOpen(f) or (g and g:IsShown()) then return end
    ns.Fight.KeepKeys()
end

-- ---------------------------------------------------------------------
-- Which book opens, Daylight UI's or the game's own (Win.Swap): the
-- header's swap icon, a link on the game's frame, the options switch.
-- ---------------------------------------------------------------------

-- Switched to the game's book: an open one is handed over (ours closes), a
-- closed one let go so it opens as itself.
function Book.GiveAway()
    if not Book.follow then return end
    if InCombatLockdown() then return DUI.AfterCombat(Book.GiveAway, "book:giveaway") end
    if Win.IsOpen(Book.frame) then shut(Book.frame) end
    Win.Followers.Release(Book.follow, "book")
end

-- Switched back: an open game book showing your own spells or talents goes
-- held aside again, and the follower's next look opens this one in its place.
function Book.TakeBack()
    local g = Book.Game()
    if not (Book.follow and g and g:IsShown()) or Win.Followers.Parked(Book.follow, "book") then return end
    if InCombatLockdown() then return DUI.AfterCombat(Book.TakeBack, "book:takeback") end
    if not DUI.bookOwnWindow or not Book.Ours(g) then return end
    Book.handed = nil
    Win.Followers.Reclaim(Book.follow, "book")
    if Book.swap then Book.swap.Paint() end
end

-- The game's book sits under this one (or will when it opens), so the Skins
-- leave it alone. Shown on its own, lent out or picked by the player, it isn't.
function Book.Covers()
    if not (Book.follow and DUI.bookOwnWindow) then return false end
    local g = Book.Game()
    return not (g and g:IsShown() and not Win.Followers.Parked(Book.follow, "book"))
end

local function pick(ours)
    DUI.bookOwnWindow = ours
    if ours and not Book.frame and ns.module then Book.Build(ns.module) end
    if not Book.follow then return end
    if ours then Book.TakeBack() else Book.GiveAway() end
end

-- Made before the window, which is only built while it's the pick.
function Book.SwapInit()
    Book.swap = Win.Swap({ scope = "Book", game = Book.Game, addon = "Blizzard_PlayerSpells", apply = pick,
        lent = function() return Book.handed == true end, take = Book.TakeBack })
end

function Book.SwapApply() if Book.swap then Book.swap.Apply() end end

-- Saved directly, without a SettingChanged, since nothing needs refilling.
function Book.SaveSpot(x, y) Book.spot.Save(x, y) end

-- The resized size from Win.Resizable, else the default from Book.SIZE.
function Book.PageSize(id)
    if Book.sizer then return Book.sizer.Size(id) end
    return Book.Base(id)
end

-- While dragging (live), only stretch or move the trees; refill fully when
-- the drag ends.
function Book.Resized(w, h, live)
    local f = Book.frame
    if not (f and Win.IsOpen(f)) then return end
    local page = f.pages[f.current]
    if f.current == "talents" then
        local T = ns.Talents
        if live and T.data and #T.data.trees > 0 then
            T.Layout(page, T.data, w, h)
            T.Search(page.search:GetText() or "")
        elseif not live then
            T.Fill(page)
        end
    elseif f.current == "spells" then
        if live then page.stack:Stretch() else ns.Spells.Fill(page, true) end
    elseif f.current == "training" then
        if live then page.stack:Stretch() else ns.Training.Refresh() end
    end
end

-- Header right-click or /dui reset: back to the default position and sizes.
function Book.ResetSpot()
    if not (ns.module and ns.module.db) then return end
    if Book.sizer then Book.sizer.Reset() end
    return Book.spot.Reset()
end

function Book.Apply()
    local f = Book.frame
    if not f then return end
    f:SetScale(Win.Scale(ns.Setting("scale")))
    if spot() and Win.IsOpen(f) then place(f) end   -- keep the dragged position at the new scale
    Win.Repaint(f)
    local talents = f.pages.talents
    if talents and talents:IsVisible() then ns.Talents.Fill(talents)   -- repaint accent rings and glows
    elseif ns.Talents then ns.Talents.stale = true end
    local spells = f.pages.spells
    -- Eased: a list switch (on the page or the options page) glides the spells to their new places.
    if spells and spells:IsVisible() then ns.Spells.Fill(spells, true, true)
    elseif ns.Spells then   -- refill on next use, and lay the combat cast buttons out ahead of a fight
        ns.Spells.dirty = true
        if ns.Fight then ns.Fight.PrelaySoon() end
    end
    local training = f.pages.training
    if training and training:IsVisible() then ns.Training.Refresh() end   -- repaint accent and gold
    if Book.follow then Win.Followers.WriteWidth(Book.follow) end
end

-- ---------------------------------------------------------------------
-- A controller: each page brings the game's own buttons for it (the
-- spellbook's, the talents', the trainer list's). LB and RB step what the
-- page has to step (schools, talent sets, chips), else the window's tabs.
-- ---------------------------------------------------------------------

local function headerTabs(f)
    local out, at = {}, nil
    for _, b in ipairs(f.tabs or {}) do
        if b:IsShown() then
            out[#out + 1] = b
            if b.id == f.current then at = #out end
        end
    end
    return out, at
end

local PAGE_TABS = { spells = "Spells", talents = "Talents", training = "Training" }

local function pageTabs(f)
    local part = ns[PAGE_TABS[f.current] or ""]
    if part and part.PadTabs then
        local list, at = part.PadTabs()
        if #list > 1 then return list, at, true end
    end
    local list, at = headerTabs(f)
    return list, at, false
end

function Book.PadSetup(f)
    local function on(page) return function() return f.current == page end end
    local list = {}
    local function add(entries) for _, e in ipairs(entries) do list[#list + 1] = e end end
    add(ns.Spells.PadKeys(on("spells")))
    add(ns.Talents.PadKeys(on("talents")))
    f.padKeys = list
    f.padSelect = function(b)
        if f.current == "talents" then return ns.Talents.PadSelect(b) end
        -- A casts through its secure key; a row it can't cast does nothing.
        if f.current == "spells" and type(b) == "table" and b.cell then return false end
        return nil
    end
    f.padTabs = function()
        local items, at = pageTabs(f)
        return items, at
    end
    f.padTabsLabel = function()
        local _, _, own = pageTabs(f)
        if not own then return L["Tabs"] end
        if f.current == "talents" then return DUI.IS_RETAIL and L["Specializations"] or L["Talent sets"] end
        return CATEGORIES or L["Categories"]
    end
end

function Book.Build(mod)
    ns.module = mod
    if Book.frame then return Book.frame end
    local S = Book.SIZE
    local f = Win.New({ name = Book.NAME, escape = false, back = "Book", w = S.spells[1], h = S.spells[2], portrait = true })
    Book.frame = f
    f.onClose = Book.Close
    Book.spot = Win.Spot(f, function() return ns.module and ns.module.db end, place)
    local SP = ns.Spells
    Win.AddPage(f, "spells", { Build = SP.Build, Fill = SP.Show, w = S.spells[1], h = S.spells[2], pieces = SP.Pieces })
    local T = ns.Talents
    Win.AddPage(f, "talents", { Build = T.Build, Fill = T.Show, w = S.talents[1], h = S.talents[2], pieces = T.Pieces })
    Win.Build(f, "spells")
    Win.Build(f, "talents")
    -- Training tab only when What's Training is loaded (Training.lua).
    local tabs = { { id = "spells", text = SPELLBOOK or L["Spellbook"] }, { id = "talents", text = TALENTS or L["Talents"] } }
    local TR = ns.Training
    if TR and TR.On() then
        Win.AddPage(f, "training", { Build = TR.Build, Fill = TR.Fill, w = S.training[1], h = S.training[2], pieces = TR.Pieces })
        Win.Build(f, "training")
        tabs[#tabs + 1] = { id = "training", text = L["Training"] }
    end
    Win.Drag(f, { save = Book.SaveSpot, reset = Book.ResetSpot })
    Win.WheelScale(f, function() return ns.Setting("scale") end, function(v) DUI:Set("Book", "scale", v) end)
    Book.sizer = Win.Resizable(f, { db = function() return ns.module and ns.module.db end,
        base = Book.Base,
        save = Book.SaveSpot, resized = Book.Resized, follow = function() return Book.follow end })
    DUI.Movers.onResetAll[#DUI.Movers.onResetAll + 1] = Book.ResetSpot   -- /dui reset
    -- Left of the X, before the tabs line up from it: the game's own book instead.
    if Book.swap then Book.swap.Icon(f) end
    Win.Tabs(f, tabs, Book.Show)
    if ns.Fight then ns.Fight.Build(f) end   -- after close and tabs exist, since the layer covers them
    Book.PadSetup(f)
    local reg = _G.EventRegistry
    if type(reg) == "table" and type(reg.RegisterCallback) == "function" then
        reg:RegisterCallback("PlayerSpellsFrame.TabSet", Book.OnTabSet, Book)
        reg:RegisterCallback("PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged", Book.FollowCategory, Book)
        if DUI.IS_RETAIL then reg:RegisterCallback("ClickBindingFrame.UpdateFrames", Book.GameNeeded, Book) end
        reg:RegisterCallback("PlayerSpellsFrame.CloseFrame", function() Book.onPet = nil end, Book)
    end
    if DUI.IS_RETAIL then DUI.RegisterEvent("USE_GLYPH", Book.GameNeeded) end
    -- Your spec changed, and with it your icon where specs are shown.
    DUI.On("PlayerSpec", function(guid)
        if guid == UnitGUID("player") and Win.IsOpen(f) then classIcon(f) end
    end)
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function() Book.FightStarts() end)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function() Book.FightEnds() end)
    DUI.RegisterEvent("PLAYER_LEVEL_UP", function(_, level)
        Book.level = type(level) == "number" and level or nil
        if Win.IsOpen(f) then header(f, f.current) end
    end)
    Book.follow = Win.Follow({ key = "book", frames = { book = Book.Game }, aside = { book = true }, changed = Book.Changed,
        leave = function() return not DUI.bookOwnWindow end })
    Book.Apply()
    return f
end
