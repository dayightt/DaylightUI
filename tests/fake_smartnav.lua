-- The game's controller navigation in the fake game: SmartNavigation and its
-- FrameControlsManager (Blizzard_GamepadSmartNavigation SmartNavigation.lua and
-- Utility.lua, Blizzard_GamepadSharedUtility FrameControlsManager.lua, forever
-- branch), as far as a window of Daylight UI meets them:
-- - stops are every visible Button, EditBox, frame with an OnMouseDown/Up script
--   or marked focusable, minus ignored ones (and their children), found again
--   only on RefreshButtonGroups, a window being listed, or a frame created inside
--   a listed window (the game hooks CreateFrame: UpdateParent);
-- - a stop inside a ScrollFrame counts only while its spot is inside that frame;
-- - the D-pad takes a jump override first (a frame, or a function's answer),
--   else the nearest stop within 45 degrees; landing in a scroll frame centers
--   the stop in it (HandleScroll); a custom cursor anchor's relative point is
--   the stop's spot (its offsets are not used);
-- - A calls OnSmartNavClick, else presses the stop; B calls the window's
--   SmartNavigationCloseHandler, else its CloseButton;
-- - selecting runs the old stop's leave and OnSmartNavDeselect, then the new
--   one's enter and OnSmartNavSelect; SetTargetButtonForFrame selects without
--   scrolling; a window gaining the focus starts on its last stop, its target,
--   else its top left one.
-- An override binding of Daylight UI's own (stub.overrides) beats the D-pad and
-- the face buttons, as in game.
local stub = require("stub")

local F = {}

local DIR = {
    UP = { x = 0, y = 1, dirKey = "up" },
    DOWN = { x = 0, y = -1, dirKey = "down" },
    LEFT = { x = -1, y = 0, dirKey = "left" },
    RIGHT = { x = 1, y = 0, dirKey = "right" },
}
F.DIR = DIR

local KEYS = { A = "PAD1", B = "PAD2", X = "PAD3", Y = "PAD4", UP = "PADDUP", DOWN = "PADDDOWN",
    LEFT = "PADDLEFT", RIGHT = "PADDRIGHT", LB = "PADLSHOULDER", RB = "PADRSHOULDER",
    MENU_LEFT = "PADBACK", MENU_RIGHT = "PADFORWARD" }

-- Geometry, worked out from the anchors as the client lays frames out.
local memo
local function num(v) v = stub.Plain(v); return type(v) == "number" and v or 0 end
local function scaleOf(w)
    local s = 1
    while type(w) == "table" do
        s = s * (tonumber(rawget(w, "__scale")) or 1)
        if rawget(w, "__ignoreScale") then break end
        w = rawget(w, "__parent")
    end
    return s
end
local function at(point, l, b, w, h)
    local x = point:find("LEFT") and l or point:find("RIGHT") and l + w or l + w / 2
    local y = point:find("TOP") and b + h or point:find("BOTTOM") and b or b + h / 2
    return x, y
end
local rectOf
rectOf = function(f)
    if f == nil or f == UIParent then return 0, 0, num(rawget(UIParent, "__w")), num(rawget(UIParent, "__h")) end
    local m = memo[f]
    if m then return m[1], m[2], m[3], m[4] end
    memo[f] = {}
    local s = scaleOf(f) / scaleOf(UIParent)
    local parent = rawget(f, "__parent")
    local w, h = num(rawget(f, "__w")) * s, num(rawget(f, "__h")) * s
    if rawget(f, "__type") == "FontString" then
        if w == 0 then w = num(f:GetStringWidth()) * s end
        if h == 0 then h = num(f:GetStringHeight()) * s end
    end
    local pts = rawget(f, "__points") or {}
    local l, b
    if parent and rawget(parent, "__scrollChild") == f then
        local pl, pb, _, ph = rectOf(parent)
        if not pl then return nil end
        l, b = pl, pb + ph + num(rawget(parent, "__vScroll")) * s - h
    elseif #pts == 0 then
        return nil
    elseif pts[1][1] == "ALL" then
        l, b, w, h = rectOf(pts[1][2] or parent)
        if not l then return nil end
    else
        local left, right, cx, top, bottom, cy
        for _, p in ipairs(pts) do
            local rel = p[2]
            if type(rel) == "string" then rel = _G[rel] end
            if not rel then rel = parent end
            local rl, rb, rw, rh = rectOf(rel)
            if not rl then return nil end
            local x, y = at(p[3] or p[1], rl, rb, rw, rh)
            x, y = x + num(p[4]) * s, y + num(p[5]) * s
            if p[1]:find("LEFT") then left = x elseif p[1]:find("RIGHT") then right = x else cx = x end
            if p[1]:find("TOP") then top = y elseif p[1]:find("BOTTOM") then bottom = y else cy = y end
        end
        if left and right then w = right - left end
        if top and bottom then h = top - bottom end
        l = left or (right and right - w) or (cx and cx - w / 2) or 0
        b = bottom or (top and top - h) or (cy and cy - h / 2) or 0
    end
    memo[f] = { l, b, w, h }
    return l, b, w, h
end
function F.Rect(f) memo = {}; return rectOf(f) end

local function ignored(f)
    if not f then return true end
    if f.smartNavigationIgnored == true or f.smartNavigationIgnoredDontPropagate == true then return true end
    local p = f:GetParent()
    if p then
        if p.smartNavigationIgnoredDontPropagate == true then return false end
        return ignored(p)
    end
    return false
end
F.Ignored = ignored

local function canFocus(f)
    local isButton = f:IsObjectType("Button") or f:IsObjectType("EditBox")
        or f:GetScript("OnMouseUp") ~= nil or f:GetScript("OnMouseDown") ~= nil
    return (isButton or f.smartNavigationCanFocus == true) and not f.smartNavigationIgnoredContainerFrame
end

-- Utility.FindButtons: the stops, each with the scroll frame it sits in.
local function find(root)
    local out = {}
    local function walk(f, scroll)
        if f ~= root and canFocus(f) then out[#out + 1] = { f, scroll } end
        if f:IsObjectType("ScrollFrame") then scroll = f end
        for _, c in ipairs({ f:GetChildren() }) do walk(c, scroll) end
    end
    walk(root)
    return out
end

-- Where the cursor sits on a stop.
local function spot(b)
    local rel = b["smartNavigationCustomCursorAnchor-relativeTo"]
    if rel then
        local l, bt, w, h = rectOf(rel)
        if not l then return nil end
        return at(b["smartNavigationCustomCursorAnchor-relativePoint"] or "CENTER", l, bt, w, h)
    end
    local l, bt, w, h = rectOf(b)
    if l then return l + w / 2, bt + h / 2 end
end
F.Spot = function(b) memo = {}; return spot(b) end

-- IsButtonValid.
local function valid(b, scroll)
    if ignored(b) or not b:IsVisible() then return nil end
    local x, y = spot(b)
    if not x then return nil end
    if scroll then
        local l, bt, w, h = rectOf(scroll)
        if not l or not (x > l and x < l + w and y > bt and y < bt + h) then return nil end
    end
    return x, y
end

local nav, manager
local savedCreate, savedSetScroll, savedRects

local function groupsOf(f)
    nav.groups[f] = find(f)
    return nav.groups[f]
end

local function select(b)
    if nav.current == b then return end
    local prev = nav.current
    if prev then
        local leave = prev:GetScript("OnLeave")   -- FocusExit (a guess: the client runs the leave script)
        if leave then leave(prev) end
        if prev.OnSmartNavDeselect then prev.OnSmartNavDeselect(prev) end
    end
    nav.current = b
    nav.trail[#nav.trail + 1] = b
    if b then
        local enter = b:GetScript("OnEnter")   -- FocusEnter (a guess, as above)
        if enter then enter(b) end
        local f = nav.active
        if f and f.SmartNavigationOnSelect then f.SmartNavigationOnSelect(f, b) end
        if nav.current == b and b.OnSmartNavSelect then b.OnSmartNavSelect(b) end
    end
end

local function topLeft(f)
    memo = {}
    local best, lx, hy = nil, math.huge, -math.huge
    for _, e in ipairs(nav.groups[f] or groupsOf(f)) do
        if valid(e[1], e[2]) then
            local l, bt = rectOf(e[1])
            if l and lx >= l and hy < bt then best, lx, hy = e[1], l, bt end
        end
    end
    return best
end

-- HandleScroll: the stop goes to the scroll frame's middle.
local function center(b, sf)
    memo = {}
    local _, y = spot(b)
    local _, sb, _, sh = rectOf(sf)
    if not y or not sb then return end
    local s = scaleOf(sf) / scaleOf(UIParent)
    local child = rawget(sf, "__scrollChild")
    local _, _, _, ch = rectOf(child)
    local max = math.max(0, (ch or 0) - sh) / s
    local v = sf:GetVerticalScroll() + (sb + sh / 2 - y) / s
    sf:SetVerticalScroll(math.max(0, math.min(max, v)))
end

local function navigate(d)
    local f = nav.active
    if not f then return end
    memo = {}
    local cur = nav.current
    if not cur then return select(topLeft(f)) end
    if not rectOf(cur) then return select(topLeft(f)) end
    local o = cur["smartNavigationOverride-" .. d.dirKey]
    if type(o) == "function" then o = o() end
    if o == true then return end
    if type(o) == "table" and valid(o) then return select(o) end
    local cx, cy = spot(cur)
    if not cx then return end
    local best, bestDist, bestScroll
    for _, e in ipairs(nav.groups[f] or groupsOf(f)) do
        local b = e[1]
        if b ~= cur then
            local x, y = valid(b, e[2])
            if x then
                local dx, dy = x - cx, y - cy
                local len = math.sqrt(dx * dx + dy * dy)
                if len > 0 then
                    local cos = (dx * d.x + dy * d.y) / len
                    if math.acos(math.max(-1, math.min(1, cos))) <= math.rad(45) + 1e-9
                        and (not bestDist or len < bestDist) then
                        best, bestDist, bestScroll = b, len, e[2]
                    end
                end
            end
        end
    end
    if not best then nav.edges = nav.edges + 1; return end
    if bestScroll then center(best, bestScroll) end
    select(best)
end

local function press(b, button)
    stub.hardware = (stub.hardware or 0) + 1
    local ok, err = pcall(function()
        for _, s in ipairs({ "OnMouseDown", "OnMouseUp" }) do
            local fn = b:GetScript(s)
            if fn then fn(b, button or "LeftButton") end
        end
        if b:IsObjectType("EditBox") then
            b:SetFocus()
        elseif b:IsObjectType("Button") then
            b:Click(button)
        end
    end)
    stub.hardware = stub.hardware - 1
    if not ok then error(err, 0) end
end

local function click()
    local b = nav.current
    if not (nav.active and b) then return end
    if b.IsEnabled and not b:IsEnabled() then return end
    if b.OnSmartNavClick then
        stub.hardware = (stub.hardware or 0) + 1
        local ok, err = pcall(b.OnSmartNavClick, b)
        stub.hardware = stub.hardware - 1
        if not ok then error(err, 0) end
        return
    end
    press(b)
end

local function close()
    local f = nav.active
    if not f then return end
    if f.SmartNavigationCloseHandler and f.SmartNavigationCloseHandler(f) then return end
    if f.CloseButton then press(f.CloseButton) end
end

-- A key of Daylight UI's own (an override binding) goes first: down then up,
-- as a player's press of the key.
local function bound(key)
    local o = stub.overrides[key]
    if not (o and o.click) then return false end
    local b = _G[o.click]
    local fn = b and b:GetScript("OnClick")
    stub.hardware = (stub.hardware or 0) + 1
    local ok, err = pcall(function()
        -- A binding's click fires on the press and the release only as the
        -- button registered for them (the client's rule).
        local types = rawget(b, "__clickTypes") or { "LeftButtonUp" }
        local downs, ups = false, false
        for _, t in ipairs(types) do
            if t == "AnyDown" or t:find("Down$") then downs = true end
            if t == "AnyUp" or t:find("Up$") then ups = true end
        end
        local button = o.button or "LeftButton"
        -- A secure button runs its action as well as its scripts.
        if b:GetAttribute("type") then fn = stub.SecureClick end
        if fn and downs then fn(b, button, true) end
        if fn and ups then fn(b, button, false) end
    end)
    stub.hardware = stub.hardware - 1
    if not ok then error(err, 0) end
    return true
end

-- A press of a controller button by name: A, B, X, Y, UP, DOWN, LEFT, RIGHT,
-- LB, RB, MENU_LEFT, MENU_RIGHT.
function F.Press(name)
    if bound(KEYS[name]) then return end
    local foot = nav.active and nav.active.fakeFooter
    if foot and foot[name] and foot[name]() then return end
    if DIR[name] then return navigate(DIR[name]) end
    if name == "A" then return click() end
    if name == "B" then return close() end
end

function F.Current() return nav and nav.current end
function F.Select(b) select(b) end
function F.Active() return manager and manager.focused end
function F.Stops(f)
    memo = {}
    local out = {}
    for _, e in ipairs(nav.groups[f or nav.active] or {}) do
        if valid(e[1], e[2]) then out[#out + 1] = e[1] end
    end
    return out
end
-- Whether a stop is one the D-pad can reach in the window's last scan, and in view.
function F.Valid(b)
    memo = {}
    for _, e in ipairs(nav.groups[nav.active] or {}) do
        if e[1] == b then return valid(b, e[2]) ~= nil end
    end
    return false
end
-- Whether a frame sits inside a scroll frame's view (or isn't in one).
function F.InView(b)
    memo = {}
    local x, y = spot(b)
    if not x then return false end
    local p = b:GetParent()
    while p do
        if p:IsObjectType("ScrollFrame") then
            local l, bt, w, h = rectOf(p)
            if not l or not (x > l and x < l + w and y > bt and y < bt + h) then return false end
        end
        p = p:GetParent()
    end
    return true
end

-- Frames pass as in game: timers, then every shown OnUpdate.
local function shown(w)
    while type(w) == "table" do
        if not rawget(w, "__shown") then return false end
        w = rawget(w, "__parent")
    end
    return true
end
function F.Step(dt)
    stub.RunTimers()
    stub.Advance(dt)
    -- Only the widgets with an OnUpdate: looking through all of them took most of
    -- the controller tests' time.
    local f = stub.NextUpdater()
    while f do
        local fn = f.__scripts.OnUpdate
        if fn and shown(f) then fn(f, dt) end
        f = stub.NextUpdater(f)
    end
    stub.RunTimers()
end
function F.Wait(seconds)
    for _ = 1, math.max(1, math.floor(seconds * 30 + 0.5)) do F.Step(1 / 30) end
end

-- The game's controller mode, on: the manager, SmartNavigation and its marks.
function F.Install(on)
    nav = { groups = setmetatable({}, { __mode = "k" }), trail = {}, edges = 0, scrolled = 0 }
    F.nav = nav
    manager = { shown = {}, calls = {} }
    F.manager = manager
    manager.shownFrames = manager.shown
    function manager:GetActiveFrame() return self.focused end
    function manager:Focus(frame)
        if self.focused == frame then return end
        local old = self.focused
        self.focused = frame
        if old then nav.last = nav.last or {}; nav.last[old] = nav.current end
        nav.active = frame
        nav.current = nil
        if old and old.UnfocusGamepad then old:UnfocusGamepad() end
        if frame then
            groupsOf(frame)
            self.isUIFocused = true
            local last = nav.last and nav.last[frame]
            memo = {}
            if last and valid(last) then select(last)
            elseif nav.target and nav.target[frame] and valid(nav.target[frame]) then select(nav.target[frame])
            else select(topLeft(frame)) end
            if frame.FocusGamepad then frame:FocusGamepad() end
        end
    end
    function manager:FrameShown(frame, _, focus)
        if C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat) then return end
        if focus == nil then focus = true end
        for _, f in ipairs(self.shown) do if f == frame then return end end
        table.insert(self.shown, frame)
        if focus or not self.focused then self:Focus(frame) end
    end
    function manager:FrameHidden(frame)
        if C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat) then return end
        for i, f in ipairs(self.shown) do if f == frame then table.remove(self.shown, i); break end end
        if self.focused == frame then self:Focus(self.shown[#self.shown]) end
        if #self.shown == 0 then self.isUIFocused = false end
    end
    manager.HandlePopupShown = manager.FrameShown
    manager.HandlePopupHide = manager.FrameHidden
    local sn = {}
    function sn:GetCurrentButton() return nav.current end
    function sn:GetActiveFrame() return nav.active end
    function sn:RefreshButtonGroups(f)
        f = f or nav.active
        if f then groupsOf(f) end
    end
    function sn:SetTargetButtonForFrame(f, b)
        nav.target = nav.target or setmetatable({}, { __mode = "k" })
        nav.target[f] = b
        if nav.active == f and b then select(b) end
    end
    function sn:SetScrollFrameForFrame(f, sf) nav.stick = nav.stick or {}; nav.stick[f] = sf end
    function sn:SelectTopLeftButton() if nav.active then select(topLeft(nav.active)) end end
    _G.SmartNavigation = sn
    _G.GamepadMode = { FrameControlsManager = manager }
    _G.InputUtil = { IsGamepadUIEnabled = function() return F.on end }
    F.on = on ~= false
    _G.SMART_NAV_INPUT_DIRECTION = DIR
    _G.SmartNavigation_MarkFrameIgnored = function(f, dont)
        if dont then f.smartNavigationIgnoredDontPropagate = true else f.smartNavigationIgnored = true end
    end
    _G.SmartNavigation_ClearIgnoreStatus = function(f)
        f.smartNavigationIgnored, f.smartNavigationIgnoredDontPropagate = nil, nil
    end
    _G.SmartNavigation_MarkFrameFocusable = function(f) f.smartNavigationCanFocus = true end
    _G.SmartNavigation_MarkFrameIgnoredContainerFrame = function(f) f.smartNavigationIgnoredContainerFrame = true end
    _G.CreateAnchor = _G.CreateAnchor or function(point, rel, relPoint, x, y)
        return { Get = function() return point, rel, relPoint or point, x or 0, y or 0 end }
    end
    _G.SmartNavigation_SetCustomCursorAnchorPointForFrame = function(f, a)
        local point, rel, relPoint
        if a then
            if a.Get then point, rel, relPoint = a:Get() else point, rel, relPoint = a[1], a[2], a[3] end
        end
        f["smartNavigationCustomCursorAnchor-point"] = point
        f["smartNavigationCustomCursorAnchor-relativeTo"] = rel
        f["smartNavigationCustomCursorAnchor-relativePoint"] = relPoint
    end
    _G.SmartNavigation_AddJumpNavigationOverride = function(b, d, to)
        if b and d then b["smartNavigationOverride-" .. d.dirKey] = to end
    end
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = function(b, d)
        if b and d then b["smartNavigationOverride-" .. d.dirKey] = nil end
    end
    -- The game hooks CreateFrame: a frame made inside a listed window has the
    -- window's stops found again.
    if not savedCreate then
        savedCreate = _G.CreateFrame
        _G.CreateFrame = function(...)
            local f = savedCreate(...)
            local p = type(f) == "table" and f:GetParent()
            while p do
                if nav and nav.groups[p] then groupsOf(p); break end
                p = p:GetParent()
            end
            return f
        end
    end
    -- A scroll frame runs its OnVerticalScroll when set, as in game.
    if not savedSetScroll then
        local mt = stub.Widget
        savedSetScroll = { mt, mt.SetVerticalScroll }
        mt.SetVerticalScroll = function(self, v)
            savedSetScroll[2](self, v)
            local fn = rawget(self, "__scripts") and self.__scripts.OnVerticalScroll
            if fn and F.fireScroll ~= false then fn(self, v) end
        end
    end
    -- Where a frame is on screen, worked out from its anchors as the client
    -- does (the fake game has none of its own), in its own scale's units.
    if not savedRects then
        local W = stub.Widget
        savedRects = {}
        local function own(f)
            memo = {}
            local l, b, w, h = rectOf(f)
            if not l then return nil end
            local s = scaleOf(f) / scaleOf(UIParent)
            return l / s, b / s, w / s, h / s
        end
        local ways = {
            GetLeft = function(l) return l end,
            GetRight = function(l, _, w) return l + w end,
            GetTop = function(_, b, _, h) return b + h end,
            GetBottom = function(_, b) return b end,
            GetCenter = function(l, b, w, h) return l + w / 2, b + h / 2 end,
            GetRect = function(l, b, w, h) return l, b, w, h end,
            GetHeight = function(_, _, _, h) return h end,
            GetWidth = function(_, _, w) return w end,
        }
        for name, way in pairs(ways) do
            savedRects[name] = W[name]
            local old = W[name]
            W[name] = function(self, ...)
                if rawget(self, "__center") or self == UIParent then return old(self, ...) end
                local l, b, w, h = own(self)
                if not l then return old(self, ...) end
                return way(l, b, w, h)
            end
        end
    end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = F.Remove
end

-- The game's world map on a controller (Blizzard_WorldMap.lua): one window with
-- two halves. It opens on its quest log; D-pad left goes to the map, right back
-- to the log, B closes it, all by the map's own footers. On the map half the
-- D-pad moves no cursor. Only its log's own children are stops there.
function F.Map(map)
    map.ScrollContainer.smartNavigationIgnored = true   -- the canvas is a group of its own
    function map:IsMapFocused() return self.currentFocus == "Map" end
    function map:IsQuestFocused() return self.currentFocus == "Quest" end
    function map:FocusMap() self.currentFocus = "Map"; select(nil) end
    function map:FocusQuests()
        self.currentFocus = "Quest"
        groupsOf(self)
        local to = nav.target and nav.target[self]
        memo = {}
        select(to and valid(to) and to or topLeft(self))
    end
    function map:FocusGamepad()
        if self.currentFocus == "Map" then self:FocusMap() else self:FocusQuests() end
    end
    local function none() return map:IsMapFocused() end
    map.fakeFooter = {
        LEFT = function() map:FocusMap(); return true end,
        RIGHT = function() if map:IsMapFocused() then map:FocusQuests(); return true end end,
        UP = none, DOWN = none, A = none,
        B = function() F.CloseMap(map); return true end,
    }
end
function F.OpenMap(map, log)
    log:Show(); map:Show()
    manager:FrameShown(map)
end
function F.CloseMap(map)
    map:Hide()
    map.currentFocus = nil
    manager:FrameHidden(map)
end

-- Turns the controller mode off for the game (the CVar), keeping the pieces.
function F.Off() F.on = false end

-- The player turns the game's controller mode on or off.
function F.SetMode(on)
    F.on = on and true or false
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    F.Wait(0.2)
end

function F.Remove()
    if savedCreate then _G.CreateFrame, savedCreate = savedCreate, nil end
    if savedSetScroll then savedSetScroll[1].SetVerticalScroll = savedSetScroll[2]; savedSetScroll = nil end
    if savedRects then
        for name, fn in pairs(savedRects) do stub.Widget[name] = fn end
        savedRects = nil
    end
    _G.SmartNavigation, _G.GamepadMode, _G.InputUtil = nil, nil, nil
    nav, manager = nil, nil
end

return F
