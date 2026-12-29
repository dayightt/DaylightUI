-- The game's controller menu wheel and its spell and pet wheels in the fake game.
--
-- GamepadRadial as Blizzard_Gamepad/UI/Radials/GamepadRadial.xml builds it, and
-- the writes its Lua makes (GamepadRadial.lua): OnShow, ActivateRadial and its
-- page dots, FillSegmentData and each segment's SetHandler, the handlers'
-- UpdateIcon and SetIcon, BeginSelection and EndSelection, OnHide, the Game Menu
-- entry's every-second icon, and UIFrameFlash's pulse (FrameUtil.lua). The
-- flyouts as Blizzard_GamepadActionBars/FlyoutRadial.lua and SpellFlyoutRadial.lua
-- lay them out: protected frames with pooled protected buttons, UpdateLayout,
-- UpdateButtonArt, UpdateMouseState, AttachToButton and SetSelection.
--
-- Every game object here records what an addon calls on it that the game never
-- lets an addon do to its wheel (move, size, show, hide, retext, re-atlas), and
-- every field the game itself writes is listed, so a field an addon added shows.

local stub = require("stub")
local Blizz = require("blizzard")

local F = {}

-- Methods an addon must never call on these frames and pieces.
F.FORBIDDEN = { "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth",
                "SetHeight", "SetParent", "SetScale", "SetAtlas", "SetTexture", "SetText", "SetFrameLevel",
                "SetFrameStrata", "SetScript", "SetRotation" }

F.writes = {}       -- { obj = , method = } for each forbidden call from an addon
local known = setmetatable({}, { __mode = "k" })   -- obj -> { [field] = true } the game wrote
local watched = {}

-- A field the game's own code (or its XML) puts on one of its objects.
local function set(obj, k, v)
    known[obj] = known[obj] or {}
    known[obj][k] = true
    obj[k] = v
end
F.set = set

local building = false   -- true while a flyout is being built: its objects are marked
local function watch(obj)
    watched[#watched + 1] = obj
    if building then rawset(obj, "__fly", true) end
    for _, name in ipairs(F.FORBIDDEN) do
        local orig = obj[name]
        if type(orig) == "function" then
            set(obj, name, function(self, ...)
                if (stub.inGame or 0) == 0 then F.writes[#F.writes + 1] = { obj = self, method = name } end
                return orig(self, ...)
            end)
        end
    end
end

-- Fields on the game's objects that the game never wrote.
function F.Strangers()
    local out = {}
    for _, obj in ipairs(watched) do
        -- Only the menu wheel's: the flyouts' buttons carry the bars' shared look.
        if rawget(obj, "__fly") then obj = {} end
        for k in pairs(obj) do
            if type(k) == "string" and k:sub(1, 2) ~= "__" and not (known[obj] and known[obj][k]) then
                out[#out + 1] = tostring(obj.__name or obj.__type) .. "." .. k
            end
        end
    end
    return out
end

-- Runs fn as the game's own code: allowed on its protected frames in a fight,
-- and an addon's hook reached from it runs tainted.
local function game(fn)
    stub.inSecure, stub.inGame = (stub.inSecure or 0) + 1, (stub.inGame or 0) + 1
    local ok, err = pcall(fn)
    stub.inSecure, stub.inGame = stub.inSecure - 1, stub.inGame - 1
    if not ok then error(err, 0) end
end
F.game = game

-- An EventRegistry callback is an addon's code, run tainted even from inside
-- the game's own OnShow (CallbackRegistry runs it through secureexecuterange).
local function trigger(event)
    local reg = _G.EventRegistry
    if type(reg) ~= "table" then return end
    Blizz.Tainted(function() reg:TriggerEvent(event) end)
end

local function tex(parent, key, atlas, layer)
    local t = parent:CreateTexture(nil, layer or "OVERLAY")
    if atlas then t:SetAtlas(atlas) end
    set(parent, key, t)
    watch(t)
    return t
end

local function text(parent, key, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
    fs:SetShadowOffset(1, -1)
    fs:SetTextColor(color[1], color[2], color[3])
    set(parent, key, fs)
    watch(fs)
    return fs
end

local NORMAL = { 1, 0.82, 0 }      -- NORMAL_FONT_COLOR
local DISABLED = { 0.5, 0.5, 0.5 } -- DISABLED_FONT_COLOR
local WHITE = { 1, 1, 1 }
F.NORMAL, F.DISABLED = NORMAL, DISABLED

-- The segments' spots from the wheel's middle (the XML's anchors).
F.SPOTS = { { 150, 0 }, { 112, 112 }, { 0, 150 }, { -112, 112 }, { -150, 0 }, { -112, -112 }, { 0, -150 }, { 112, -112 } }
F.CURRENT, F.OTHER = "gamepad-radialgamemenu-cursorbg-neutral", "gamepad-radialgamemenu-cursorbg-inactive"

-- The pages (GamepadRadial.lua mainMenuPages), as entries with a label and
-- their up/down/disabled atlases. Page 3 has spots with nothing.
-- The atlas each entry really uses: most are named after the entry, a few are not,
-- and PvP has one picture for up and down and its own when it can't be toggled.
local ATLAS = { lfd = "groupfinder", store = "shop", guild = "communities", buffs = "viewbuffs",
                tracking = "minimapsettings", map = "quests", menu = "gamemenu", time = "stopwatch" }
local function entry(key, label)
    if key == "pvp" then
        return { key = key, label = label, enabled = true,
                 icons = { up = "Crosshair_PVP_128", down = "Crosshair_PVP_128", disabled = "Crosshair_UnablePVP_128" } }
    end
    local a = "gamepad-radial-icon-" .. (ATLAS[key] or key)
    return { key = key, label = label, icons = { up = a, down = a .. "-down", disabled = a .. "-disabled" }, enabled = true }
end
local function pages()
    return {
        { entry("lfd", "Group Finder"), entry("legacy", "Legacy"), entry("store", "Shop"), entry("guild", "Guild"),
          entry("social", "Social"), entry("buffs", "Buffs"), entry("tracking", "Tracking"), entry("collections", "Collections") },
        { entry("bags", "Bags"), entry("professions", "Professions"), entry("character", "Character"), entry("talents", "Talents"),
          entry("map", "Map"), entry("chat", "Chat"), entry("menu", "Game Menu"), entry("spellbook", "Spellbook") },
        { entry("time", "Time"), entry("calendar", "Calendar"), false, false, entry("pvp", "PvP"), false, false, false },
    }
end
-- The target emote page: its own header, a file icon per entry, no paging.
local function emotes()
    local list = { header = "Target Emotes" }
    for i = 1, 8 do list[i] = { label = "Emote " .. i, icon = 3750314, enabled = true } end
    return list
end
F.GAME_MENU = { page = 2, index = 7 }

-- GamepadRadialSegmentMixin:GetIconOffset
local function iconOffset(i, kind)
    local d = kind == "string" and 50 or 20
    local a = math.rad((i - 1) * 45)
    return -d * math.cos(a), -d * math.sin(a)
end

-- BasicSegmentHandler:SetIcon, then UpdateIcon's color and disabled art.
local function setIcon(seg, icon)
    local kind = type(icon)
    local w = 38
    if kind == "string" then
        seg.SegmentIcon:SetAtlas(icon)
        w = 57
    else
        seg.SegmentIcon:SetTexture(icon or 132311)
    end
    seg.SegmentIcon:SetScale(1)
    seg.SegmentIcon:SetSize(w, w)
    local x, y = iconOffset(seg:GetID(), kind)
    seg.SegmentIcon:ClearAllPoints()
    seg.SegmentIcon:SetPoint("CENTER", x, y)
    seg.IconLabel:ClearAllPoints()
    seg.IconLabel:SetPoint("CENTER", seg.SegmentIcon, "CENTER", 0, -35)
end

local function updateIcon(seg, e)
    local desaturate = false
    if e.icons then
        if not e.enabled then setIcon(seg, e.icons.disabled) else setIcon(seg, e.icons.up) end
    else
        setIcon(seg, e.icon)
        desaturate = not e.enabled
    end
    local c = e.enabled and NORMAL or DISABLED
    seg.IconLabel:SetTextColor(c[1], c[2], c[3])
    seg.SegmentIcon:SetDesaturated(desaturate)
    seg.SegmentDisabled:SetShown(not e.enabled)
end

-- UIFrameFlashStop (FrameUtil.lua): alpha back to 1, shown again.
local function flashStop(icon)
    set(icon, "flashTimer", nil)
    icon:SetAlpha(1)
    if icon.showWhenDone then icon:Show() end
end

-- GamepadRadialSegmentMixin:SetHandler with MicroMenuButtonHandler's Attach and Detach.
local function setHandler(w, seg, e)
    local cur = w.__fake.handlers[seg]
    if cur then
        seg.NotificationOverlay:Hide()
        set(seg.SegmentIcon, "showWhenDone", true)
        flashStop(seg.SegmentIcon)
    end
    w.__fake.handlers[seg] = e or nil
    if not e then
        seg:Hide()
        return
    end
    updateIcon(seg, e)
    if e.news then seg.NotificationOverlay:Show() end
    seg.IconLabel:SetText(e.label)
    seg:Show()
end

local function isPaging(w) return w.__fake.pageIndex ~= nil end

-- GamepadRadialMixin:BeginSelection / EndSelection
local function beginSelection(w, i)
    local seg = w.SegmentList[i]
    if w.currentIndex == 0 then w.SegmentHighlight:Show() end
    if w.currentIndex ~= i then
        set(w, "currentIndex", i)
        local x, y = F.SPOTS[i][1], F.SPOTS[i][2]
        w.SegmentHighlight:ClearAllPoints()
        w.SegmentHighlight:SetPoint("CENTER", w.Background, x, y)
        w.SegmentHighlight:SetRotation(math.rad((i - 1) * 45 - 270))
        local e = w.__fake.handlers[seg]
        w.SegmentHighlight:SetDesaturated(not (e and e.enabled))
        w.SegmentHighlight:Show()
    end
end
local function endSelection(w)
    if w.currentIndex == 0 then return end
    set(w, "currentIndex", 0)
    w.SegmentHighlight:Hide()
end

-- GamepadRadialMixin:ActivateRadial (a page number, or the emote list)
local function activate(w, radial)
    local fake = w.__fake
    local list
    if type(radial) == "number" then
        fake.pageIndex = radial
        list = fake.pages[radial]
    else
        fake.pageIndex = nil
        list = radial
    end
    set(w, "currentMainMenuPageIndex", fake.pageIndex)
    if fake.pageIndex then
        for i, ind in ipairs(w.pageIndicators) do ind:SetAtlas(i == fake.pageIndex and F.CURRENT or F.OTHER) end
    end
    for _, ind in ipairs(w.pageIndicators) do ind:SetShown(fake.pageIndex ~= nil) end
    w.PageLeftInputPrompt:SetShown(fake.pageIndex ~= nil)
    w.PageRightInputPrompt:SetShown(fake.pageIndex ~= nil)
    w.PageIndicatorBackground:SetShown(fake.pageIndex ~= nil)
    w.HeaderText:SetText(list.header or "Main Menu")
    set(w, "currentPage", list)
    for i, seg in ipairs(w.SegmentList) do setHandler(w, seg, list[i] or nil) end
    if w.currentIndex ~= 0 then beginSelection(w, w.currentIndex) end
end

local function indicator(parent, key, x, y, label)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(20, 20)
    f:SetPoint("CENTER", parent, "CENTER", x, y)
    set(parent, key, f)
    watch(f)
    tex(f, "Highlight", "options_list_active"):Hide()
    local fs = text(f, "Label", NORMAL)
    if label then fs:SetText(label) else f:Hide() end
    return f
end

-- GamepadRadial, built before Daylight UI loads, as in game.
local function buildWheel()
    local w = CreateFrame("Frame", "GamepadRadial", UIParent)
    rawset(w, "__fake", { handlers = {}, pages = pages() })
    w:SetSize(400, 590)
    w:SetPoint("CENTER", UIParent, "CENTER", 312, 0)
    w:SetFrameStrata("DIALOG")
    w:Hide()
    watch(w)
    local header = text(w, "HeaderText", WHITE)
    header:SetText("Main Menu")
    tex(w, "PageIndicatorCenter", F.CURRENT)
    tex(w, "PageIndicatorLeft", F.CURRENT)
    tex(w, "PageIndicatorRight", F.OTHER)
    tex(w, "Background", "gamepad-radial-menu-wheelbg")
    w.Background:SetPoint("CENTER", w, "CENTER", 0, 10)
    tex(w, "SegmentHighlight", "gamepad-radial-menu-selected")
    tex(w, "PageIndicatorBackground", "gamepad-radial-menu-toptext")
    local cas = CreateFrame("Frame", nil, w)
    set(w, "ContextActionSelector", cas)
    watch(cas)
    tex(cas, "RadialSelectorBackground", "gamepad-radial-menu-bottomtext")
    tex(cas, "ContextIcon"):Hide()
    indicator(cas, "IndicatorTop", 0, 30, "Target Emotes")
    indicator(cas, "IndicatorRight", 100, 0)
    indicator(cas, "IndicatorBottom", 0, -30, "Sit")
    indicator(cas, "IndicatorLeft", -100, 0)
    for _, key in ipairs({ "PageLeftInputPrompt", "PageRightInputPrompt" }) do
        local f = CreateFrame("Frame", nil, w)
        f:SetSize(26, 26)
        set(w, key, f)
        watch(f)
    end
    local list = {}
    for i = 1, 8 do
        local seg = CreateFrame("Frame", nil, w)
        seg:SetID(i)
        seg:SetSize(60, 60)
        seg:SetPoint("CENTER", w.Background, "CENTER", F.SPOTS[i][1], F.SPOTS[i][2])
        watch(seg)
        text(seg, "TextContainerLabel", WHITE):Hide()
        text(seg, "IconLabel", NORMAL)
        tex(seg, "SegmentIcon", "gamepad-radial-icon-bags")
        tex(seg, "NotificationOverlay", "UI-HUD-MicroMenu-Communities-Icon-Notification"):Hide()
        tex(seg, "SegmentDisabled", "gamepad-radial-menu-disabled")
        set(seg, "radial", w)
        list[i] = seg
        set(w, "Segment" .. i, seg)
    end
    set(w, "SegmentList", list)
    set(w, "currentIndex", 0)
    -- The mixin's OnShow and OnHide, as far as they touch the wheel.
    w:SetScript("OnShow", function(self)
        set(self, "isCancelled", false)
        set(self, "currentIndex", 0)
        set(self, "pageIndicators", { self.PageIndicatorLeft, self.PageIndicatorCenter, self.PageIndicatorRight })
        activate(self, self.__fake.openPage or 2)
        self.SegmentHighlight:Hide()
        trigger("Gamepad.ShowMainMenu")
    end)
    w:SetScript("OnHide", function(self)
        for _, seg in ipairs(self.SegmentList) do setHandler(self, seg, nil) end
        trigger("Gamepad.HideMainMenu")
    end)
    return w
end
function F.Wheel()
    local w
    game(function() w = buildWheel() end)
    return w
end

local function W() return _G.GamepadRadial end

-- The player opens the wheel (it always opens on page 2; page = another to
-- start on, for tests).
function F.Open(page)
    game(function()
        W().__fake.openPage = page
        W():Show()
    end)
end
function F.Close() game(function() W():Hide() end) end

-- The right stick pointing at segment i (0 = back in the middle).
function F.Point(i)
    game(function()
        if i == 0 then endSelection(W()) else beginSelection(W(), i) end
    end)
end

-- The right stick pressed in: CancelSelection. Nothing is picked, and the stick
-- must come back to the middle before it points again.
function F.Cancel()
    game(function()
        set(W(), "isCancelled", true)
        endSelection(W())
    end)
end

-- LB / RB: the previous or next page (NextPage / PreviousPage).
function F.Page(dir)
    game(function()
        local w = W()
        local cur = w.__fake.pageIndex
        if not cur then return end
        local n = cur + dir
        if n > 3 then n = 1 elseif n < 1 then n = 3 end
        activate(w, n)
    end)
end

-- D-pad up: the target emote page.
function F.Emotes() game(function() activate(W(), emotes()) end) end

-- An entry's micro button switched off or on (its OnDisable/OnEnable callback:
-- UpdateIcon on the segment showing it).
function F.Disable(page, index, off)
    game(function()
        local w = W()
        local e = w.__fake.pages[page][index]
        e.enabled = not off
        if w.__fake.pageIndex == page then updateIcon(w.SegmentList[index], e) end
    end)
end

-- The Game Menu entry's handler OnUpdate, every second while it shows:
-- mainMenuMicroButtonHandler:UpdateIcon with the download status's atlas.
function F.Tick(atlas)
    game(function()
        local w = W()
        if w.__fake.pageIndex ~= F.GAME_MENU.page then return end
        local seg = w.SegmentList[F.GAME_MENU.index]
        setIcon(seg, atlas or "gamepad-radial-icon-gamemenu")
        seg.IconLabel:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3])
        seg.SegmentIcon:SetDesaturated(false)
        seg.SegmentDisabled:SetShown(false)
    end)
end

-- UIFrameFlash's OnUpdate on a pulsing entry's picture: alpha a this frame,
-- hidden at the bottom of a beat when a is 0. nil stops it (UIFrameFlashStop).
function F.Pulse(i, a)
    game(function()
        local icon = W().SegmentList[i].SegmentIcon
        if a == nil then
            set(icon, "showWhenDone", true)
            flashStop(icon)
            return
        end
        set(icon, "flashTimer", 0)
        set(icon, "syncId", "microbutton")
        icon:SetAlpha(a)
        if a > 0 then icon:Show() else icon:Hide() end
    end)
end

-- What the player sees of a game texture: nothing when hidden, at alpha 0, or
-- under a mask that sits off it.
function F.Unseen(t)
    if not t:IsVisible() or t:GetAlpha() == 0 then return true end
    for _, m in ipairs(t.__masks or {}) do
        local p = (m.__points or {})[1]
        if p and (math.abs(p[4] or 0) >= 500 or math.abs(p[5] or 0) >= 500) then return true end
    end
    return false
end

-- ---------------------------------------------------------------------
-- The flyouts
-- ---------------------------------------------------------------------

-- CIRCLE_STYLE_PROPERTIES (FlyoutRadial.lua)
local CIRCLE = {
    backgroundAtlas = "gamepad-flyout-circular-base", backdropAtlas = "gamepad-flyout-circular-slot-backdrop",
    disabledAtlas = "gamepad-flyout-circular-slot-disabled", downAtlas = "gamepad-flyout-circular-slot-down",
    downMaskAtlas = "gamepad-flyout-circular-slot-down-mask", maskAtlas = "gamepad-flyout-circular-slot-mask",
    normalAtlas = "gamepad-flyout-circular-slot-normal", overOverlayAtlas = "gamepad-flyout-circular-slot-over-border",
    selectedAtlas = "gamepad-flyout-circular-slot-selected", selectedOverlayAtlas = "gamepad-flyout-circular-slot-highlight",
    autoCastCornersAtlas = "gamepad-actionbar-circleslot-petautocastcorners",
    autoCastMaskAtlas = "gamepad-actionbar-circleslot-petautocast-mask",
    cooldownSwipeTexture = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
    iconSize = 36, offsetRadius = 60,
}
F.CIRCLE = CIRCLE

local function segmentOffset(r, i)
    local a = (math.pi / 4) * (i - 1)
    return math.floor(r * math.sin(a) + 0.5), math.floor(r * math.cos(a) + 0.5)
end

-- GamepadFlyoutPopupButtonMixin:UpdateButtonArt
local function updateButtonArt(b)
    local s = b.style
    local list = {
        { b.icon, nil, "BORDER" }, { b.CheckedTexture, s.selectedAtlas, "BACKGROUND" },
        { b.CheckedOverlayTexture, s.selectedOverlayAtlas }, { b.DisabledTexture, s.disabledAtlas, "BACKGROUND" },
        { b.IconMask, s.maskAtlas }, { b.HighlightTexture, s.overOverlayAtlas, "ARTWORK" },
        { b.NormalTexture, s.normalAtlas, "BACKGROUND" }, { b.PushedTexture, s.downAtlas, "BACKGROUND" },
        { b.AutoCastOverlay.Corners, s.autoCastCornersAtlas }, { b.AutoCastOverlay.Mask, s.autoCastMaskAtlas },
    }
    for _, t in ipairs(list) do
        local r, atlas, layer = t[1], t[2], t[3]
        r:ClearAllPoints()
        r:SetPoint("CENTER")
        if atlas then r:SetAtlas(atlas, true) end
        if layer then r:SetDrawLayer(layer) end
    end
    b.cooldown:SetSwipeTexture(s.cooldownSwipeTexture)
    b.icon:SetSize(s.iconSize, s.iconSize)
    b:SetChecked(false)
    b.CheckedOverlayTexture:SetShown(false)
    b.SlotArt:Hide()
    b.SlotBackground:Hide()
end

-- GamepadFlyoutPopupButtonMixin:UpdateMouseState (no mouse over in these tests)
local function updateMouseState(b)
    b.HighlightTexture:SetShown(b.isSelected == true)
    b.IconMask:SetAtlas(b.style.maskAtlas, true)
    b.icon:SetPoint("CENTER")
end

-- A flyout button as SmallActionButtonTemplate, FlyoutPopupButtonTemplate and
-- SecureFrameTemplate give it: protected, 32 x 32, the action button's parts.
-- Its own action button code isn't run: the flyout's code above writes its art.
local function makeFlyButton(f)
    local b = CreateFrame("CheckButton", nil, f, "SecureFrameTemplate")
    watch(b)
    b:SetSize(32, 32)
    for _, k in ipairs({ "icon", "IconMask", "SlotArt", "SlotBackground", "Flash", "Border", "NewActionTexture",
                         "DisabledTexture", "CheckedOverlayTexture" }) do
        local t = b:CreateTexture()
        set(b, k, t)
    end
    b.icon:AddMaskTexture(b.IconMask)
    for _, k in ipairs({ "Normal", "Pushed", "Highlight", "Checked" }) do
        local t = b:CreateTexture()
        set(b, k .. "Texture", t)
        set(b, "Get" .. k .. "Texture", function() return t end)
    end
    for _, k in ipairs({ "HotKey", "Count", "Name" }) do set(b, k, b:CreateFontString()) end
    local cd = CreateFrame("Cooldown", nil, b)
    function cd:SetSwipeTexture(t) self.__swipeTexture = t end
    set(b, "cooldown", cd)
    local auto = CreateFrame("Frame", nil, b)
    for _, k in ipairs({ "Corners", "Mask", "Shine" }) do auto[k] = auto:CreateTexture() end
    set(b, "AutoCastOverlay", auto)
    set(b, "SetChecked", function(self, on) rawset(self, "__checked", on == true) end)
    set(b, "GetChecked", function(self) return rawget(self, "__checked") == true end)
    b:Hide()
    return b
end

-- A flyout as GamepadFlyoutTemplate builds it: protected, hidden, with its
-- background, eight slot backdrops, the selection indicator and arrow.
local function buildFlyout(name)
    if type(_G.GameTooltip) ~= "table" then
        _G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
        GameTooltip:Hide()
    end
    -- The fake game's tooltip has no spell filler of its own.
    if not GameTooltip.SetSpellByID then GameTooltip.SetSpellByID = function() end end
    local f = CreateFrame("Frame", name, UIParent, "SecureFrameTemplate")
    f:SetSize(200, 200)
    f:SetPoint("CENTER")
    f:Hide()
    watch(f)
    tex(f, "Background", nil, "BACKGROUND")
    local backdrops = {}
    for i = 1, 8 do backdrops[i] = tex(f, "SlotBackdrop" .. i, nil, "BORDER") end
    set(f, "SlotBackdrops", backdrops)
    tex(f, "SelectionIndicator", "gamepad-flyout-selection-indicator"):Hide()
    local arrow = CreateFrame("Frame", nil, f)
    set(f, "SelectionArrow", arrow)
    watch(arrow)
    tex(arrow, "Texture", "gamepad-flyout-selection-arrow")
    arrow:Hide()
    set(f, "buttons", {})
    -- The pool's buttons, made up front: an action button's template code can't
    -- run in a fight in the fake game. Daylight UI never sees one until the game
    -- first shows it in the flyout, as with a button the game's pool makes then.
    local pool = {}
    for i = 1, 8 do pool[i] = makeFlyButton(f) end
    rawset(f, "__pool", pool)
    return f
end
function F.Flyout(name)
    local f
    building = true
    game(function() f = buildFlyout(name) end)
    building = false
    return f
end

-- The spell flyout opening with n spells: SpellFlyoutMixin:Toggle (buttons from
-- the pool, icons, layout indexes), UpdateLayout, then AttachToButton and Show.
function F.OpenFlyout(f, n)
    game(function()
        local pool = f.__pool
        local list = {}
        for i = 1, n do
            local b = pool[i]
            b.icon:SetTexture(1000 + i)
            set(b, "spellID", 500 + i)
            set(b, "layoutIndex", i)
            set(b, "isSelected", false)
            b:Show()
            list[i] = b
        end
        for i = n + 1, #pool do pool[i]:Hide() end
        set(f, "buttons", list)
        -- UpdateLayout
        for i, bd in ipairs(f.SlotBackdrops) do
            local x, y = segmentOffset(CIRCLE.offsetRadius, i)
            bd:ClearAllPoints()
            bd:SetPoint("CENTER", x, y)
            bd:SetAtlas(CIRCLE.backdropAtlas, true)
        end
        -- LayoutChildren: every circle shown, then hidden under each button.
        for _, bd in ipairs(f.SlotBackdrops) do bd:Show() end
        for i, b in ipairs(list) do
            set(b, "style", CIRCLE)
            updateButtonArt(b)
            updateMouseState(b)
            local x, y = segmentOffset(CIRCLE.offsetRadius, i)
            b:ClearAllPoints()
            b:SetPoint("CENTER", f, "CENTER", x, y)
            if f.SlotBackdrops[i] then f.SlotBackdrops[i]:Hide() end
        end
        f:SetFrameStrata("DIALOG")
        f.Background:SetAtlas(CIRCLE.backgroundAtlas, true)
        f.SelectionIndicator:SetWidth(32)
        -- AttachToButton
        f.SelectionArrow:Hide()
        f.SelectionIndicator:Hide()
        f:Show()
    end)
end

-- The right stick pointing at button i of the open flyout (nil = back in the
-- middle): UpdateSelection and SetSelection.
function F.PointFlyout(f, i)
    game(function()
        local b = i and f.buttons[i] or nil
        if b then
            f.SelectionIndicator:Show()
            local x, y = segmentOffset(38, i)
            f.SelectionArrow:ClearAllPoints()
            f.SelectionArrow:SetPoint("CENTER", f, "CENTER", x, y)
            f.SelectionArrow.Texture:SetRotation(math.pi / 2 - (math.pi / 4) * (i - 1))
            f.SelectionIndicator:SetRotation(math.pi - (math.pi / 4) * (i - 1))
        else
            f.SelectionIndicator:Hide()
        end
        local old = f.selection
        if old == b then return end
        if old then
            set(old, "isSelected", false)
            updateMouseState(old)
            if not b then
                GameTooltip:Hide()
                f.SelectionArrow:Hide()
                f.SelectionIndicator:SetDesaturated(true)
            end
        end
        if b then
            if not old then GameTooltip:Show() end
            set(b, "isSelected", true)
            updateMouseState(b)
            GameTooltip:SetSpellByID(b.spellID, false, true)
            f.SelectionArrow:Show()
            f.SelectionIndicator:SetDesaturated(false)
        end
        set(f, "selection", b)
    end)
end

function F.CloseFlyout(f)
    game(function()
        if f.selection then
            set(f.selection, "isSelected", false)
            updateMouseState(f.selection)
            GameTooltip:Hide()
            set(f, "selection", nil)
        end
        f:Hide()
    end)
end

function F.Reset()
    F.writes = {}
    for i = #watched, 1, -1 do watched[i] = nil end
end

return F
