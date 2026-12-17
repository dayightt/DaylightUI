local stub = require("stub")
local NW = require("npcworld")

-- The vendor's shelf on a controller. The game's D-pad (Blizzard_GamepadSmartNavigation,
-- SmartNavigation.lua and Utility.lua) finds every stop in a window by itself and moves to
-- the nearest one within 45 degrees of the press, measured from each stop's middle (or
-- its custom cursor anchor). This file lays the window out the way the client does and
-- moves through it by those rules.

local function controls()
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.SmartNavigation = { RefreshButtonGroups = function() end, GetCurrentButton = function() end,
        SetTargetButtonForFrame = function() end }
    -- The game's marks (Utility.lua): plain fields the navigation reads.
    _G.SmartNavigation_MarkFrameIgnored = function(f, dontPropagate)
        if dontPropagate then f.smartNavigationIgnoredDontPropagate = true else f.smartNavigationIgnored = true end
    end
    _G.SmartNavigation_MarkFrameIgnoredContainerFrame = function(f) f.smartNavigationIgnoredContainerFrame = true end
    _G.SmartNavigation_MarkFrameFocusable = function(f) f.smartNavigationCanFocus = true end
    _G.SmartNavigation_SetCustomCursorAnchorPointForFrame = function(f, a) f.smartNavigationCustomCursorAnchor = a end
    _G.SMART_NAV_INPUT_DIRECTION = { UP = { x = 0, y = 1, dirKey = "up" }, DOWN = { x = 0, y = -1, dirKey = "down" },
        LEFT = { x = -1, y = 0, dirKey = "left" }, RIGHT = { x = 1, y = 0, dirKey = "right" } }
    _G.SmartNavigation_AddJumpNavigationOverride = function(b, dir, to) b["smartNavigationOverride-" .. dir.dirKey] = to end
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = function(b, dir) b["smartNavigationOverride-" .. dir.dirKey] = nil end
    _G.CreateAnchor = function(point, relativeTo, relativePoint, x, y)
        return { point = point, relativeTo = relativeTo, relativePoint = relativePoint or point, x = x or 0, y = y or 0 }
    end
end

local function load()
    -- Set inside the load: its reset first runs the test before's undo.
    local world = NW.world({})
    stub.Load({ before = function() controls(); world() end })
    -- After the load: its reset runs the undo list first.
    stub.onReset[#stub.onReset + 1] = function()
        _G.InputUtil, _G.GamepadMode, _G.SmartNavigation = nil, nil, nil
        _G.SmartNavigation_MarkFrameIgnored, _G.SmartNavigation_MarkFrameIgnoredContainerFrame = nil, nil
        _G.SmartNavigation_MarkFrameFocusable, _G.SmartNavigation_SetCustomCursorAnchorPointForFrame = nil, nil
        _G.SMART_NAV_INPUT_DIRECTION, _G.SmartNavigation_AddJumpNavigationOverride = nil, nil
        _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = nil
    end
    return stub.npc.Window
end

local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

-- Layout: each region's left, bottom, width and height from its anchors, as the
-- client places them. A scroll child sits at its scroll frame's top left.
local SCREEN_W, SCREEN_H = 1920, 1080
local function pointsOf(f)
    local out = {}
    for _, p in ipairs(rawget(f, "__points") or {}) do
        local point, a2, a3, a4, a5 = p[1], p[2], p[3], p[4], p[5]
        local rel, relPoint, x, y
        if type(a2) == "number" then rel, relPoint, x, y = nil, point, a2, a3
        else
            rel = a2
            if type(a3) == "number" then relPoint, x, y = point, a3, a4
            else relPoint, x, y = a3 or point, a4, a5 end
        end
        if type(rel) == "string" then rel = _G[rel] end
        out[#out + 1] = { point, rel or rawget(f, "__parent"), relPoint, x or 0, y or 0 }
    end
    return out
end

local function at(point, l, b, w, h)
    local x = point:find("LEFT") and l or point:find("RIGHT") and l + w or l + w / 2
    local y = point:find("TOP") and b + h or point:find("BOTTOM") and b or b + h / 2
    return x, y
end

local rectOf
local memo
rectOf = function(f)
    if f == nil or f == UIParent then return 0, 0, SCREEN_W, SCREEN_H end
    local m = memo[f]
    if m then return m[1], m[2], m[3], m[4] end
    memo[f] = { 0, 0, 0, 0 }   -- a loop reads as empty
    local pts = pointsOf(f)
    local l, b, w, h
    local parent = rawget(f, "__parent")
    if #pts == 0 then
        if parent and rawget(parent, "__scrollChild") == f then
            local pl, pb, pw, ph = rectOf(parent)
            w, h = rawget(f, "__w") or 0, rawget(f, "__h") or 0
            l, b = pl, pb + ph + (rawget(parent, "__vScroll") or 0) - h
        else
            return nil
        end
    elseif pts[1][1] == "ALL" then
        l, b, w, h = rectOf(pts[1][2])
    else
        local left, right, cx, top, bottom, cy
        for _, p in ipairs(pts) do
            local rl, rb, rw, rh = rectOf(p[2])
            if not rl then return nil end
            local x, y = at(p[3], rl, rb, rw, rh)
            x, y = x + p[4], y + p[5]
            local point = p[1]
            if point:find("LEFT") then left = x elseif point:find("RIGHT") then right = x else cx = x end
            if point:find("TOP") then top = y elseif point:find("BOTTOM") then bottom = y else cy = y end
        end
        w = (left and right) and (right - left) or (rawget(f, "__w") or 0)
        h = (top and bottom) and (top - bottom) or (rawget(f, "__h") or 0)
        l = left or (right and right - w) or (cx and cx - w / 2) or 0
        b = bottom or (top and top - h) or (cy and cy - h / 2) or 0
    end
    memo[f] = { l, b, w, h }
    return l, b, w, h
end

-- The game's rules (Utility.lua SmartNavigation_IsFrameIgnored, SmartNavigation_CanFocusFrame,
-- Utility.FindButtons; SmartNavigation.lua IsButtonValid, GetButtonInfoInDirection).
local function ignored(f)
    if not f then return true end
    if f.smartNavigationIgnored == true or f.smartNavigationIgnoredDontPropagate == true then return true end
    local parent = f:GetParent()
    if parent then
        if parent.smartNavigationIgnoredDontPropagate == true then return false end
        return ignored(parent)
    end
    return false
end

local function canFocus(f)
    local isButton = f:IsObjectType("Button") or f:IsObjectType("EditBox")
    if not isButton then isButton = f:GetScript("OnMouseUp") ~= nil or f:GetScript("OnMouseDown") ~= nil end
    return (isButton or f.smartNavigationCanFocus == true) and f.smartNavigationIgnoredContainerFrame ~= true
end

local function findButtons(root)
    local group = { buttons = {}, scrolls = {} }
    local function walk(f, list)
        if canFocus(f) and f ~= root then list[#list + 1] = f end
        local scroll = f:IsObjectType("ScrollFrame")
        local into = list
        if scroll then
            local info = { scroll = f, buttons = {} }
            group.scrolls[#group.scrolls + 1] = info
            into = info.buttons
        end
        for _, c in ipairs({ f:GetChildren() }) do walk(c, into) end
    end
    walk(root, group.buttons)
    return group
end

local function spotOf(b)
    local a = b.smartNavigationCustomCursorAnchor
    if a then
        local l, bt, w, h = rectOf(a.relativeTo)
        if not l then return nil end
        return at(a.relativePoint, l, bt, w, h)
    end
    local l, bt, w, h = rectOf(b)
    if not l then return nil end
    return l + w / 2, bt + h / 2
end

local function valid(b, scroll)
    if ignored(b) or not b:IsVisible() then return nil end
    local x, y = spotOf(b)
    if not x then return nil end
    if scroll then
        local l, bt, w, h = rectOf(scroll)
        if not (x > l and x < l + w and y < bt + h and y > bt) then return nil end
    end
    return x, y
end

local DIRS = { up = { 0, 1 }, down = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 } }
local BUFFER = math.rad(45)

local function move(root, from, dir)
    memo = {}
    -- Navigate: a jump override wins when its frame is valid (no scroll check).
    local jump = from["smartNavigationOverride-" .. dir]
    if jump == true then return nil end
    if type(jump) == "table" and not ignored(jump) and jump:IsVisible() and rectOf(jump) then return jump end
    local group = findButtons(root)
    local cx, cy = spotOf(from)
    local d = DIRS[dir]
    local best, bestDist
    local function look(list, scroll)
        for _, b in ipairs(list) do
            local x, y = valid(b, scroll)
            if b ~= from and x then
                local dx, dy = x - cx, y - cy
                local len = math.sqrt(dx * dx + dy * dy)
                if len > 0 then
                    local cos = (dx * d[1] + dy * d[2]) / len
                    local angle = math.acos(math.max(-1, math.min(1, cos)))
                    if angle <= BUFFER and (not bestDist or len < bestDist) then best, bestDist = b, len end
                end
            end
        end
    end
    look(group.buttons)
    for _, s in ipairs(group.scrolls) do look(s.buttons, s.scroll) end
    return best
end

local function tiles(N)
    local out = {}
    for _, p in ipairs(N.frame.pages.shop.pieces or {}) do
        if type(p.spec) == "table" and p.spec.shopItem and p:IsVisible() then out[#out + 1] = p end
    end
    return out
end

local GOODS = {}
for i = 1, 7 do GOODS[i] = { name = "Ware " .. i, price = 10 * i } end

T.test("npc shop on a controller: the D-pad goes to the next tile in that direction and reaches every one", function()
    local N = load()
    NW.Merchant({ items = GOODS })
    frame(30)
    local root, page = N.frame, N.frame.pages.shop
    local t = tiles(N)
    T.eq(#t, 7, "seven wares on the shelf")
    local function name(b) return b and b.spec and b.spec.shopItem and b.spec.shopItem.name or tostring(b) end
    -- Rows of two: 1 2 / 3 4 / 5 6 / 7.
    T.eq(name(move(root, t[1], "right")), "Ware 2", "right from the first goes to its neighbour")
    T.eq(name(move(root, t[2], "left")), "Ware 1", "left comes back")
    T.eq(name(move(root, t[1], "down")), "Ware 3", "down stays in the left column")
    T.eq(name(move(root, t[2], "down")), "Ware 4", "and in the right one")
    T.eq(name(move(root, t[5], "down")), "Ware 7", "down to the last, alone on its row")
    T.eq(name(move(root, t[3], "up")), "Ware 1", "up goes back")
    T.eq(name(move(root, t[4], "left")), "Ware 3", "left in a lower row")
    T.eq(move(root, t[2], "up"), page.search, "up from the right column's top goes to the search box")
    T.eq(move(root, page.search, "down"), t[1], "down from the search box lands on the first ware")
    T.eq(move(root, t[1], "up"), page.search, "and up from it goes back to the search box")
    -- Every tile can be reached from the first one.
    local seen, queue = { [t[1]] = true }, { t[1] }
    while #queue > 0 do
        local b = table.remove(queue, 1)
        for dir in pairs(DIRS) do
            local n = move(root, b, dir)
            if n and not seen[n] then seen[n] = true; queue[#queue + 1] = n end
        end
    end
    for i, b in ipairs(t) do T.truthy(seen[b], "Ware " .. i .. " can be reached") end
    -- The page itself (it takes a bag item dropped on it) is no stop of its own.
    for _, b in ipairs(findButtons(root).buttons) do T.truthy(b ~= page, "the page isn't a stop") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("npc on a controller: turned on with the vendor already open, the shelf is ready and Goodbye drops its Esc", function()
    local N = load()
    local on = false
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
    NW.Merchant({ items = GOODS })
    frame(30)
    local root, page = N.frame, N.frame.pages.shop
    local function goodbye()
        for _, b in ipairs(page.foot.buttons) do
            if b:IsShown() and b.spec.onClick == N.Goodbye then return b.spec.key end
        end
    end
    T.truthy(goodbye(), "with a mouse it names the key")
    on = true
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    frame(5)
    T.isnil(goodbye(), "on a controller it doesn't")
    local t = tiles(N)
    T.eq(move(root, t[1], "right"), t[2], "right from the first goes to its neighbour")
    T.eq(move(root, t[2], "up"), page.search, "up from the right column's top goes to the search box")
    for _, b in ipairs(findButtons(root).buttons) do T.truthy(b ~= page, "the page isn't a stop") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
