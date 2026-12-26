-- Replaces a game window with a Daylight UI one without touching the game's code.
-- The game's window is reparented ("parked") under a hidden frame, so every
-- way of opening and closing it still runs the game's own code, just out of
-- sight. A frame under a hidden parent gets no OnShow/OnHide, so this polls
-- IsShown every frame and reports changes. While every parked window is hidden
-- that one look is all a frame costs; the rest is gone through every Follow.REST s.
--
--   Win.Follow({ key = "npc", frames = { gossip = function() return GossipFrame end, ... },
--                width = function() return 400 end,          -- panel width the window takes
--                changed = function(kind, shown) ... end,    -- a game window was shown or hidden
--                onPark = function(kind, frame, parked) ... end })  -- optional: parked (true) or given back
--                pin = function(kind, frame) ... end      -- optional: each poll while parked and shown, out of combat
--                leave = function(kind) ... end    -- optional: true leaves that window the game's (the player picked it)
--
-- Parking only happens out of combat. Until then the game's own window shows
-- instead. Load-on-demand addons (the trainer) are parked as they load.
--
-- def.aside = { kind = true } parks under the aside holder instead: shown, but
-- see-through and tiny, and never clipped. Needed for windows that check
-- IsVisible as they open (the trainer closes itself otherwise) or end their
-- session in OnHide. The window then takes the game's spot with Follow.PlaceOn,
-- since the parked frame itself is a dot in the corner.
-- Follow.Lend gives a shown window back for a while (Beast Training) and it is
-- parked again once hidden. Follow.Unpark hands a hidden window back right as
-- combat starts, so the game's window can open untainted in the fight.
--
-- Another addon (TradeSkillMaster's vendor, say) may take over a parked window
-- by moving it off screen, shrinking it, or reparenting it. That reads as
-- changed(kind, false, true): the Daylight UI window closes but leaves the game's session open.
-- If it is given back, changed(kind, true).

local _, DUI = ...

local Win = DUI.Win

local Follow = {}
Win.Followers = Follow

Follow.hidden = CreateFrame("Frame", nil, UIParent)   -- child of UIParent so parked windows keep their scale and position
Follow.hidden:Hide()
-- Windows that must stay really shown (the trainer closes itself unless it is
-- visible, others end their session in OnHide) wait here: see-through, and
-- small enough that nothing in them can be clicked. Never a clipping frame.
Follow.ASIDE_SCALE = 0.001
Follow.aside = CreateFrame("Frame", nil, UIParent)
Follow.aside:SetSize(1, 1)
Follow.aside:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
Follow.aside:SetAlpha(0)
Follow.aside:SetScale(Follow.ASIDE_SCALE)
Follow.aside:EnableMouse(false)
DUI.Pixel.Holder(Follow.aside)
Follow.GAP = 20   -- space between the window and the next game window
Follow.AWAY = 10000    -- offsets this large mean the window was moved off screen on purpose
Follow.SHRUNK = 0.01   -- scales below this mean the window was shrunk away
Follow.REST = 0.1      -- how often everything is checked while no parked window is open

local list = {}
local waiting, waitingN = {}, 0   -- the parked windows, looked at every frame
local stale, restIn = true, 0     -- true: something was parked or given back since
local open = false                -- one was open at the last look: its closing counts too

local function plain(v) return type(v) == "number" and not DUI.IsSecret(v) end

local function homeOf(def, kind)
    if def.aside and def.aside[kind] then return Follow.aside end
    if def.held[kind] then return Follow.aside end
    return Follow.hidden
end

local function frameOf(def, kind)
    local get = def.frames[kind]
    local f = get and get()
    return type(f) == "table" and f or nil
end

-- The game opens its next window beside the open one, as far over as that
-- one's width (GetUIPanelWidth): its "width" layout attribute if it has one,
-- else the frame's own width. Daylight UI never writes layout attributes. An
-- attribute keeps the taint of whoever wrote it, so the game's next ShowUIPanel
-- read it back and ran tainted, and in a fight it was then blocked from what it
-- did next (the spellbook's action bar grids). Sizing the parked frame itself
-- leaves nothing tainted behind. A window with a layout width of its own is
-- left alone, since the game reads that and not the frame.
local function ownWidth(f)
    local own = type(UIPanelWindows) == "table" and UIPanelWindows[f:GetName() or ""]
    if type(own) == "table" and own.width ~= nil then return true end
    return type(f.GetAttribute) == "function" and f:GetAttribute("UIPanelLayout-width") ~= nil
end

-- Out of combat only, since another addon may have put secure buttons in it.
local function writeWidth(def, f, kind)
    if not def.width or ownWidth(f) then return end
    if InCombatLockdown() then
        DUI.AfterCombat(function() Follow.WriteWidth(def) end, "follow:width:" .. def.key)
        return
    end
    if def.home[kind] == nil then
        local w = f:GetWidth()
        if not plain(w) then return end
        def.home[kind] = w
    end
    f:SetWidth(math.floor(def.width() + Follow.GAP + 0.5))
end

-- The game's own width back, before it shows the window as itself.
local function restoreWidth(def, kind, f)
    local w = def.home[kind]
    if w == nil then return end
    if InCombatLockdown() and f:IsProtected() then
        DUI.AfterCombat(function()
            if not def.parked[kind] or Follow.Away(def, kind) then restoreWidth(def, kind, f) end
        end, "follow:home:" .. def.key .. kind)
        return
    end
    def.home[kind] = nil
    f:SetWidth(w)
end

-- The game's fit-to-text buttons (a profession's Create and Create All) size
-- themselves to their label and never shrink. Under the aside holder's tiny
-- scale a label measures hundreds of times wider than on screen, since text
-- can't be drawn that small, so a button refitted there came back wider than
-- the screen. Once the window is at its real scale again, each one is sized
-- to its label as the game would. The game's panel tabs size themselves to their
-- word as they show, so they came back as wide as the screen too (the Auction
-- House's Buy tab); each shown one runs its own sizing again.
local function isPanelTab(f)
    return type(f.Text) == "table" and type(f.Left) == "table" and type(f.Right) == "table"
        and type(f.IsVisible) == "function" and f:IsVisible()
end

local function refitTab(tab)
    if type(tab.OnShow) == "function" then return DUI.SafeCall(tab.OnShow, tab) end
    if type(PanelTemplates_TabResize) ~= "function" then return end
    -- As PanelTabButtonMixin:OnShow does.
    local p = tab:GetParent() or {}
    DUI.SafeCall(PanelTemplates_TabResize, tab, p.tabPadding, nil, p.minTabWidth, p.maxTabWidth)
end

local function refit(frame, depth)
    if depth > 8 or type(frame.GetChildren) ~= "function" then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if type(child.FitToText) == "function" and type(child.GetTextWidth) == "function" then
            local w, pad, now = child:GetTextWidth(), child.fitTextWidthPadding or 0, child:GetWidth()
            if plain(w) and plain(pad) and plain(now) and w > 0 and now > w + pad then child:SetWidth(w + pad) end
        elseif isPanelTab(child) then
            refitTab(child)
        end
        refit(child, depth + 1)
    end
end

local function realSize(def, kind, f)
    if homeOf(def, kind) ~= Follow.aside then return end
    refit(f, 1)
    -- Again next frame, in case the client measures the labels at the new
    -- scale only once it has laid the window out.
    C_Timer.After(0, function() if f:GetParent() == UIParent then refit(f, 1) end end)
end

local function giveBack(def, kind, f)
    stale = true
    f:SetParent(UIParent)
    realSize(def, kind, f)
    def.held[kind] = nil
    def.parked[kind] = nil
    if DUI.Pad then DUI.Pad.Remember(f) end
    restoreWidth(def, kind, f)
    if def.onPark then DUI.SafeCall(def.onPark, kind, f, false) end
    DUI.Fire("GameWindowBack", def.key, kind, f)   -- the skins dress it now it shows as itself
end

local function park(def)
    for kind in pairs(def.frames) do
        local f = frameOf(def, kind)
        if f and not def.parked[kind] and not f:IsShown() and not (def.lent and def.lent[kind])
            and not (def.leave and def.leave(kind)) then
            stale = true
            f:SetParent(homeOf(def, kind))
            def.parked[kind] = true
            writeWidth(def, f, kind)
            if def.onPark then DUI.SafeCall(def.onPark, kind, f, true) end
        end
    end
end

-- Closes one of the game's windows from Daylight UI's code. Never HideUIPanel:
-- from addon code the game's panel manager runs under the addon's taint and writes
-- down which window holds which side of the screen, and the game's next
-- ShowUIPanel reads that first and ran tainted (the world map's quest pins were
-- then blocked, out of a fight too). A plain Hide leaves the side marked taken,
-- and the game's next ShowUIPanel clears it in its own run. A protected window
-- can't be hidden in a fight: false, and it stays open.
function Win.HideGame(g)
    if type(g) ~= "table" or not g:IsShown() then return true end
    if InCombatLockdown() and g:IsProtected() then return false end
    g:Hide()
    return true
end

-- The game's window behind a Daylight UI one, while it's open out of sight: the
-- frame filed under the def's own key (a mailbox, not its letter).
function Follow.Open(def)
    local f = frameOf(def, def.key)
    if f and def.parked[def.key] and f:IsShown() and not Follow.Away(def, def.key) then return f end
    return nil
end

local function gameX(g)
    local name = g:GetName()
    local x = g.CloseButton or (type(name) == "string" and _G[name .. "CloseButton"])
    return type(x) == "table" and type(x.Click) == "function" and x or nil
end

-- A left click on f's X closes the game's window through the game's own X.
-- After Win.HideGame the game still counts its window as open until the next one
-- opens, and an addon that asks (an action camera freeing the mouse while a window
-- is up) kept the mouse free. Only the game's code may clear that, so a secure
-- button over the X presses the game's X, then the X does all it does anyway: if
-- the game's window is somehow still open, that closes it the plain way. In a
-- fight, and from a controller or Escape, only the X's own click runs.
-- game() -> the game's window while it's open out of sight, or nil.
local closer
function Win.GameClose(f, game)
    local x = f.close
    if not x then return end
    local function on() return closer ~= nil and closer.button ~= nil and closer.button.row == x end
    local function drop() if on() then closer.Hide() end end
    x:HookScript("OnEnter", function()
        -- A closing window still takes the mouse as it fades, so the mouse resting
        -- on the X must not bring the button back.
        if on() or InCombatLockdown() or not Win.IsOpen(f) then return end
        local g = game()
        local theirs = g and gameX(g)
        if not theirs then return end
        if not closer then
            closer = Win.Caster({ name = "DaylightUIWindowClose", above = function() return closer.over end,
                reach = function() return DUI.Widgets.CLOSE_REACH_LEFT, DUI.Widgets.CLOSE_REACH, DUI.Widgets.CLOSE_REACH, DUI.Widgets.CLOSE_REACH end,
                enter = function(row) row:GetScript("OnEnter")(row) end,
                leave = function(row) row:GetScript("OnLeave")(row) end,
                -- Gone before the window is: left up, it would stay under a mouse that doesn't move.
                post = function(row, button)
                    if button ~= "LeftButton" then return end
                    closer.Hide()
                    row:Click()
                end })
        end
        closer.over = f
        local b = closer.Over(x, { ["*type1"] = "click", clickbutton = theirs })
        if b and not closer.pressed then
            closer.pressed = true
            for _, script in ipairs({ "OnMouseDown", "OnMouseUp" }) do
                b:SetScript(script, function(self, button)
                    if self.row and button == "LeftButton" then self.row:GetScript(script)(self.row, button) end
                end)
            end
        end
    end)
    -- Closed by its key, resized or rescaled under a still mouse: the X is
    -- somewhere else now, or gone.
    x:HookScript("OnHide", drop)
    f:HookScript("OnSizeChanged", drop)
    f.dropGameClose = drop
end

-- Temporarily hand a parked, shown window back to the game. Out of combat
-- only. It gets parked again once it hides.
function Follow.Lend(def, kind)
    local f = frameOf(def, kind)
    if not (f and def.parked[kind]) then return false end
    if InCombatLockdown() then return false end
    def.lent[kind] = true
    giveBack(def, kind, f)
    return true
end

-- Hand a parked, hidden window back for a while, so a secure click can open it
-- as itself: the game's own code then runs its OnShow, untainted. Showing it
-- from addon code instead runs that OnShow under the addon's taint, which broke
-- Guild Control for the rest of the session (seen in game). Parked again once it
-- hides. Out of combat only.
function Follow.Hand(def, kind)
    local f = frameOf(def, kind)
    if not (f and def.parked[kind]) or InCombatLockdown() or f:IsShown() then return false end
    def.lent[kind] = true
    giveBack(def, kind, f)
    return true
end

-- Park a window while it is still shown: a lent profession overview that turns
-- into a recipe list, or one the player switches back from the game's look. Aside
-- only: a hidden parent would fire its OnHide and close the trade skill. Out of
-- combat only.
function Follow.Reclaim(def, kind)
    local f = frameOf(def, kind)
    if not (f and not def.parked[kind] and homeOf(def, kind) ~= Follow.hidden) then return false end
    if InCombatLockdown() or not f:IsShown() then return false end
    def.lent[kind] = nil
    stale = true
    f:SetParent(homeOf(def, kind))
    def.parked[kind] = true
    writeWidth(def, f, kind)
    if def.onPark then DUI.SafeCall(def.onPark, kind, f, true) end
    return true
end

-- Park an open window whose place is the hidden holder, without hiding it: it
-- waits on the aside holder until it closes, then goes under the hidden one as
-- usual. For a window whose OnHide ends its session (a talk with an NPC) that
-- the player takes back from the game's look mid-session. Out of combat only.
function Follow.Hold(def, kind)
    local f = frameOf(def, kind)
    if not (f and not def.parked[kind] and homeOf(def, kind) == Follow.hidden) then return false end
    if InCombatLockdown() or not f:IsShown() then return false end
    def.held[kind] = true
    def.lent[kind] = nil
    stale = true
    f:SetParent(Follow.aside)
    def.parked[kind] = true
    writeWidth(def, f, kind)
    if def.onPark then DUI.SafeCall(def.onPark, kind, f, true) end
    return true
end

-- Is this window waiting on the aside holder until it closes?
function Follow.Held(def, kind) return def.held[kind] == true end

-- Hand a parked, hidden window back for the fight about to start. Called from
-- PLAYER_REGEN_DISABLED, where InCombatLockdown may already return true, so it
-- doesn't check. A shown window stays parked until it closes.
function Follow.Unpark(def, kind)
    local f = frameOf(def, kind)
    if not (f and def.parked[kind]) or f:IsShown() then return false end
    giveBack(def, kind, f)
    return true
end

-- The player picked the game's window: a parked one goes back for good, lent if
-- it's open (Daylight UI's closes), else simply let go. Out of combat only.
function Follow.Release(def, kind)
    local f = frameOf(def, kind)
    if not (f and def.parked[kind]) or InCombatLockdown() then return false end
    if f:IsShown() then return Follow.Lend(def, kind) end
    giveBack(def, kind, f)
    return true
end

function Follow.Parked(def, kind) return def.parked[kind] == true end

-- Has another addon taken this parked, shown window?
function Follow.Away(def, kind)
    local f = frameOf(def, kind)
    if not (f and def.parked[kind]) then return false end
    if f:GetParent() ~= homeOf(def, kind) then return true end
    local scale = f:GetScale()
    if plain(scale) and scale < Follow.SHRUNK then return true end
    -- Only an offset from the screen counts: one from another frame is in the
    -- parked frame's own units, which under the aside holder are a thousand times
    -- larger (the profession window pinned to Daylight UI's).
    local _, rel, _, x, y = f:GetPoint(1)
    if rel ~= nil and rel ~= UIParent then return false end
    return (plain(x) and math.abs(x) >= Follow.AWAY) or (plain(y) and math.abs(y) >= Follow.AWAY) or false
end
-- Where the game placed g's top-left corner, as offsets from UIParent's top
-- left in UIParent units, whatever g's parent is. Read from its anchor, since a
-- parked frame's own position is the holder's corner. Nil when it hangs on
-- another frame or a number can't be read.
local function share(name, a, b)
    if name:find(a) then return 0 end
    if name:find(b) then return 1 end
    return 0.5
end

function Follow.Home(g)
    local point, rel, relPoint, x, y = g:GetPoint(1)
    if point == nil or (rel ~= nil and rel ~= UIParent) then return nil end
    local s, w, h = g:GetScale(), g:GetWidth(), g:GetHeight()
    if not (plain(x) and plain(y) and plain(s) and plain(w) and plain(h)) then return nil end
    relPoint = relPoint or point
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local left = share(relPoint, "LEFT", "RIGHT") * W + x * s - share(point, "LEFT", "RIGHT") * w * s
    local top = -share(relPoint, "TOP", "BOTTOM") * H + y * s + share(point, "TOP", "BOTTOM") * h * s
    return left, top
end

-- Put f's top-left corner where the game placed g.
function Follow.PlaceOn(f, g)
    local x, y = Follow.Home(g)
    if not x then return false end
    local s = f:GetScale()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / s, y / s)
    return true
end

function Follow.Shown(def, kind) return def.shown[kind] == true end

-- Another addon put a parked window back on the screen itself, so it's the game's
-- again for now: its buttons and its place as they'd be if it was given back.
local function taken(def, kind, f)
    if f:GetParent() ~= UIParent or homeOf(def, kind) ~= Follow.aside then return end
    if InCombatLockdown() then
        DUI.AfterCombat(function() if Follow.Away(def, kind) then taken(def, kind, f) end end,
            "follow:taken:" .. def.key .. kind)
        return
    end
    realSize(def, kind, f)
    if def.onPark then DUI.SafeCall(def.onPark, kind, f, false) end
end

-- Goes through every followed window. Follow.Watch says when.
function Follow.Tick()
    for _, def in ipairs(list) do
        local need = false
        for kind in pairs(def.frames) do
            local f = frameOf(def, kind)
            local on = f ~= nil and def.parked[kind] == true and f:IsShown() == true
            local away = on and Follow.Away(def, kind)
            if away then on = false end
            if on ~= (def.shown[kind] == true) then
                def.shown[kind] = on
                -- Another addon showing it as itself gets it at the game's width.
                if away then
                    restoreWidth(def, kind, f)
                    taken(def, kind, f)
                elseif on then writeWidth(def, f, kind) end
                if def.changed then DUI.SafeCall(def.changed, kind, on, away) end
            end
            -- A held window closed: under the hidden holder from here on. A
            -- game window can't be moved in a fight, so there it waits.
            if f and def.held[kind] and not f:IsShown() and not InCombatLockdown() then
                def.held[kind] = nil
                if def.parked[kind] and f:GetParent() == Follow.aside then f:SetParent(Follow.hidden) end
            end
            if on and DUI.Pad then DUI.Pad.KeepOff(f) end   -- keep gamepad focus off the hidden window
            -- Game windows are protected in combat, so pinning waits.
            if on and def.pin and not InCombatLockdown() then def.pin(kind, f) end
            -- One another addon left on the screen has closed: parked again below.
            if f and def.parked[kind] and not f:IsShown() and f:GetParent() == UIParent then def.parked[kind] = nil end
            if f and def.lent[kind] and not f:IsShown() then def.lent[kind] = nil end
            if f and not def.parked[kind] and not (def.leave and def.leave(kind)) then need = true end
        end
        if need then DUI.AfterCombat(def.parkFn, def.parkKey) end
    end
end

local function gather()
    stale = false
    local n = 0
    for _, def in ipairs(list) do
        for kind in pairs(def.frames) do
            local f = def.parked[kind] == true and frameOf(def, kind)
            if f then n = n + 1; waiting[n] = f end
        end
    end
    for i = n + 1, waitingN do waiting[i] = nil end
    waitingN = n
end

local function anyOpen()
    for i = 1, waitingN do
        if waiting[i]:IsShown() then return true end
    end
    return false
end

-- Runs every frame while anything is followed. A parked window that is open or
-- just closed, or one just parked or given back, gets the full check on that
-- same frame.
function Follow.Watch(dt)
    restIn = restIn - (dt or 0)
    if not (stale or open or restIn <= 0 or anyOpen()) then return end
    restIn = Follow.REST
    Follow.Tick()
    gather()
    open = anyOpen()
end

local watcher = CreateFrame("Frame")
watcher:Hide()
watcher:SetScript("OnUpdate", function(_, dt) Follow.Watch(dt) end)
Follow.watcher = watcher

-- A load-on-demand addon's windows exist now and aren't shown yet.
DUI.RegisterEvent("ADDON_LOADED", function()
    if InCombatLockdown() then return end
    for _, def in ipairs(list) do park(def) end
end)

function Win.Follow(def)
    def.parked, def.shown, def.lent, def.home, def.held = {}, {}, {}, {}, {}
    -- Built once. Tick queues this every frame in combat while a window is
    -- unparked, and a fresh closure and string each time would be garbage.
    def.parkFn = function() park(def) end
    def.parkKey = "follow:" .. def.key
    list[#list + 1] = def
    stale = true
    DUI.AfterCombat(def.parkFn, def.parkKey)
    watcher:Show()
    return def
end

-- Call when the window is resized or rescaled.
function Follow.WriteWidth(def)
    for kind in pairs(def.frames) do
        local f = frameOf(def, kind)
        if f and def.parked[kind] then writeWidth(def, f, kind) end
    end
end
