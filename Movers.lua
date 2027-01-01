-- Every movable DaylightUI frame registers here. Positions are saved as
-- CENTER offsets from UIParent's CENTER in UIParent units, so they survive
-- scale changes. Unlock mode shows a labeled handle over each frame.

local _, DUI = ...
local L = DUI.L

local Movers = {}
DUI.Movers = Movers

Movers.GRID = 16

-- Default positions as CENTER offsets from UIParent's CENTER, stored the same
-- way saves are. A frame with no saved spot, or a reset one, goes here, else
-- to the default its module registered.
Movers.DEFAULTS = {
    ["unitframes.player"] = { -207.78, -303.89 },
    ["unitframes.target"] = { 207.78, -303.89 },
    ["unitframes.focus"] = { 687.78, -176.11 },
    ["unitframes.pet"] = { -256.11, -352.22 },
    ["buffs.buff"] = { 496.11, 543.89 },
}

local entries, order, handles = {}, {}, {}
local grid, gridDirty = nil, true

-- The play area: on a very wide screen the player can keep Daylight UI inside
-- a narrower part of it (General > Size), full height and centered. It's about
-- the monitor, so it's saved account-wide like the UI scale. UIParent itself
-- never changes: pieces still hang off UIParent, their default offsets moved in
-- by the area's inset, and saved spots (offsets from the middle) mean the same
-- in either.

Movers.PLAY_AREAS = { full = "Full screen", ["21:9"] = "21:9", ["16:9"] = "16:9" }
Movers.PLAY_ORDER = { "full", "21:9", "16:9" }
Movers.PLAY_SHAPES = { ["21:9"] = 21 / 9, ["16:9"] = 16 / 9 }
-- A shape is offered only when it's this much narrower than the screen (a
-- 3440x1440 screen is 2.39 wide, sold as 21:9, so 21:9 isn't offered there).
Movers.PLAY_NEAR = 0.04

function Movers.PlayAreaShape()
    local v = DUI.DB.Root().playArea
    return Movers.PLAY_SHAPES[v] and v or "full"
end

-- The play area's width in UIParent units: the screen's, or less when a
-- narrower shape is picked.
function Movers.Width()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local shape = Movers.PLAY_SHAPES[Movers.PlayAreaShape()]
    if not (shape and type(w) == "number" and type(h) == "number") then return w end
    return math.min(w, h * shape)
end

-- How far in from the screen's side edges the play area's are (0 at full width).
function Movers.Inset()
    return math.max(0, (UIParent:GetWidth() - Movers.Width()) / 2)
end

-- An x offset from UIParent's point relPoint, moved in so it counts from the
-- play area's point instead (the left side right, the right side left).
function Movers.AreaX(relPoint, x)
    local s = Movers.ANCHOR_SIGN[relPoint]
    return (x or 0) - (s and s[1] or 0) * Movers.Inset()
end

-- The menu's choices: Full screen, then each shape narrower than this screen.
-- The one picked stays listed even when the screen changed under it.
function Movers.PlayAreaChoices()
    local values, keys = {}, {}
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local aspect = (type(w) == "number" and type(h) == "number" and h > 0) and w / h or 0
    local picked = Movers.PlayAreaShape()
    for _, k in ipairs(Movers.PLAY_ORDER) do
        local s = Movers.PLAY_SHAPES[k]
        if not s or k == picked or s < aspect * (1 - Movers.PLAY_NEAR) then
            values[k] = Movers.PLAY_AREAS[k]
            keys[#keys + 1] = k
        end
    end
    return values, keys
end

local function ratio(frame)
    return frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- opts.scale: nil means the frame is scaled here (Movers.Scale), false means
-- never scaled (no mouse wheel on its handle), and a function(s) means the
-- area scales its own pieces by s (times any size setting of its own).
-- opts.proxy: the frame is placed by something else (the game's Edit Mode).
-- Its handle moves on its own, the position is saved, and opts.onMoved(key)
-- is called. The frame itself is never touched, unless opts.scale is a
-- function: then the size is still ours (the handle takes the wheel), and
-- that function is the only thing done to the frame.
-- opts.corner: the point it stays pinned by until the player picks one
-- (default CENTER). opts.onCorner(key): for a proxy that places itself,
-- called when one is picked.
-- opts.size(): the handle's width and height, for a proxy whose frame's own
-- size isn't what the player sees (a game container that grows per popup).
-- opts.onDrag(x, y): a proxy whose frame isn't moved by the handle, told the
-- handle's spot each frame it moves (dragged, snapped, reset), so something
-- shown there can come along.
-- opts.detach(key): while suspended (attached to another frame) its handle
-- still shows where the frame is, and grabbing it calls this first. It must
-- free the frame (Movers.Suspend(key, false)) so the drag moves it from there.
-- opts.seen(): the frame the player sees, when that isn't the moved frame
-- itself (a box drawn around it, a list hanging from it). Snapping to other
-- frames lines that one up.
-- opts.bottom: starts at the screen's bottom edge with its default function
-- taking its height from Movers.Above, and glides when that room changes.
-- default: { point, rel, relPoint, x, y } for a frame never moved, or a
-- function returning one (a default that follows other settings).
function Movers.Register(frame, key, label, default, opts)
    assert(not entries[key], "mover already registered: " .. key)
    local proxy = opts and opts.proxy or false
    entries[key] = { frame = frame, key = key, label = label, default = default,
                     proxy = proxy, onMoved = opts and opts.onMoved,
                     follow = opts and opts.follow, home = opts and opts.home,
                     minW = opts and opts.minW, minH = opts and opts.minH,
                     active = opts and opts.active, scale = opts and opts.scale,
                     corner = opts and opts.corner, onCorner = opts and opts.onCorner,
                     bottom = opts and opts.bottom,
                     size = opts and opts.size, onDrag = opts and opts.onDrag,
                     detach = opts and opts.detach, seen = opts and opts.seen,
                     padHidden = opts and opts.padHidden }
    order[#order + 1] = key
    if proxy then
        if type(opts.scale) == "function" then Movers.Apply(key) end
        return
    end
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    Movers.Apply(key)
end

function Movers.Get(key) return entries[key] end

-- Every handle's label in English (tests/locale_keys.lua lists them for
-- translation; the handles draw them through L).
function Movers.Labels()
    local out = {}
    for _, key in ipairs(order) do out[#out + 1] = entries[key].label end
    return out
end
function Movers.Handle(key) return handles[key] end

-- Room along the screen's bottom edge. A bar along it (the data bar) reports
-- how tall it is, and pieces never moved by hand start above it. A piece the
-- player placed stays exactly where it is.

Movers.ROOM_GAP = 2
local bottomRoom = 0

function Movers.BottomRoom() return bottomRoom end

-- A default spot y px above the screen's bottom, clear of that room.
function Movers.Above(y)
    if bottomRoom <= 0 then return y end
    return math.max(y, bottomRoom + Movers.ROOM_GAP)
end

function Movers.SetBottomRoom(px)
    if px == bottomRoom then return end
    local moving = {}
    for _, key in ipairs(order) do
        local e = entries[key]
        if e.bottom and not e.suspended and type(e.default) == "function"
           and not Movers.Valid(DUI.DB.Positions()[key]) then
            moving[e] = e.default()[5]
        end
    end
    bottomRoom = px
    for e, y in pairs(moving) do
        Movers.Apply(e.key)
        local d = (y - e.default()[5]) / (e.frame:GetEffectiveScale() / UIParent:GetEffectiveScale())
        -- In combat, a protected piece (an action bar) moves once combat ends.
        if d ~= 0 and e.frame:IsShown() and not (InCombatLockdown() and e.frame:IsProtected()) then
            DUI.Motion.Glide(e.frame, 0, d, DUI.Motion.SLOW)
        end
    end
    DUI.Fire("BottomRoomChanged", px)
end

-- A suspended mover keeps its saved position but stops placing its frame and
-- shows no handle, unless it can be pulled free (opts.detach). Used while a
-- frame is attached to another one.
function Movers.Suspend(key, suspended)
    local e = entries[key]
    if not e then return end
    e.suspended = suspended and true or false
    if e.suspended and handles[key] and not e.detach then handles[key]:Hide() end
    if not e.suspended then Movers.Apply(key) end
    if not e.suspended or e.detach then Movers.Recheck(key) end
end

-- Moving an attached piece by hand frees it first, so it moves from where it is.
local function loosen(e)
    if e.suspended and e.detach then e.detach(e.key) end
end

-- A saved position is { x, y }, two finite numbers. Anything else (a damaged
-- import, an old bug) is ignored and the frame takes its default spot.
local function finite(n) return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge end
function Movers.Valid(pos)
    return type(pos) == "table" and finite(pos[1]) and finite(pos[2])
end

local function savedAt(key)
    local saved = DUI.DB.Positions()[key]
    if Movers.Valid(saved) then return saved end
end

-- Size: the master Scale (General) times the piece's own, which the mouse
-- wheel over its handle sets in unlock mode (general.frameScales[key]).

Movers.STEP, Movers.MIN, Movers.MAX = 0.05, 0.5, 2

local function pieceScales()
    local g = DUI.DB.General()
    if type(g.frameScales) ~= "table" then g.frameScales = {} end
    return g.frameScales
end

-- The piece's own size (1 = as built).
function Movers.PieceScale(key)
    local v = pieceScales()[key]
    if type(v) ~= "number" or v ~= v then return 1 end
    return math.max(Movers.MIN, math.min(Movers.MAX, v))
end

-- The size a piece is drawn at: the master Scale times its own.
function Movers.Scale(key)
    local g = DUI.DB.General()
    local master = type(g.scale) == "number" and g.scale or 1
    return master * (key and Movers.PieceScale(key) or 1)
end

-- Whether the piece can be sized at all (and so takes the wheel).
function Movers.Scalable(key)
    local e = entries[key]
    if not e or e.scale == false then return false end
    return not e.proxy or type(e.scale) == "function"
end

local function applyScale(e)
    if e.scale == false then return end
    local s = Movers.Scale(e.key)
    if type(e.scale) == "function" then
        e.scale(s)
    elseif e.frame:GetScale() ~= s then
        e.frame:SetScale(s)
    end
end

-- Anchor: which point of a piece stays put (general.frameAnchors[key]), so a
-- growing window grows away from a screen corner. A save still keeps its
-- CENTER offset (x, y, which every reader wants) and adds that point's own
-- offset (at, ax, ay), which is what actually places the frame.

Movers.ANCHORS = { "CENTER", "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
Movers.ANCHOR_SIGN = { CENTER = { 0, 0 }, TOPLEFT = { -1, 1 }, TOP = { 0, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { -1, 0 },
    RIGHT = { 1, 0 }, BOTTOMLEFT = { -1, -1 }, BOTTOM = { 0, -1 }, BOTTOMRIGHT = { 1, -1 } }

local function pieceAnchors()
    local g = DUI.DB.General()
    if type(g.frameAnchors) ~= "table" then g.frameAnchors = {} end
    return g.frameAnchors
end

function Movers.Corner(key)
    local e = entries[key]
    if not e then return nil end
    local at = pieceAnchors()[key]
    return Movers.ANCHOR_SIGN[at] and at or e.corner or "CENTER"
end

-- Whether a piece can be pinned by another point. A proxy only if it places itself.
function Movers.Cornerable(key)
    local e = entries[key]
    return e and (not e.proxy or e.onCorner ~= nil) or false
end

-- Point `at` of a w x h box centered on (x, y).
function Movers.PointOf(at, x, y, w, h)
    local s = Movers.ANCHOR_SIGN[at] or Movers.ANCHOR_SIGN.CENTER
    return x + s[1] * w / 2, y + s[2] * h / 2
end

-- Where a piece that was never moved starts, worked out from its default:
-- the point that holds it (at, ax, ay), its center (x, y), and which screen
-- side the default hangs from (-1 left, 1 right, 0 neither). nil for a piece
-- the game places, one attached to another frame, or one whose default hangs
-- off another frame (it follows that frame anyway). sw, sh: the screen to
-- work it out on (the play area's width and UIParent's height when not
-- given), for a profile made on another screen.
local function rawSpot(key, sw, sh)
    local e = entries[key]
    if not e or e.proxy or e.suspended then return nil end
    local fixed = Movers.DEFAULTS[key]
    if fixed and fixed.at then
        -- Held by one of its points at an offset from the screen's center.
        local s = Movers.ANCHOR_SIGN[fixed.at]
        if not (s and finite(fixed.ax) and finite(fixed.ay)) then return nil end
        local r = ratio(e.frame)
        return fixed.at, fixed.ax, fixed.ay, fixed.ax - s[1] * (e.frame:GetWidth() or 0) * r / 2,
            fixed.ay - s[2] * (e.frame:GetHeight() or 0) * r / 2, 0
    end
    if fixed then return "CENTER", fixed[1], fixed[2], fixed[1], fixed[2], 0 end
    local d = e.default
    if type(d) == "function" then d = d() end
    if type(d) ~= "table" then return nil end
    local rel = d[2]
    if type(rel) == "string" then rel = _G[rel] end
    if rel ~= nil and rel ~= UIParent then return nil end
    local at, on = Movers.ANCHOR_SIGN[d[1]] and d[1], Movers.ANCHOR_SIGN[d[3] or d[1]]
    if not at or not on then return nil end
    local r = ratio(e.frame)
    local ax = on[1] * (sw or Movers.Width()) / 2 + (d[4] or 0)
    local ay = on[2] * (sh or UIParent:GetHeight()) / 2 + (d[5] or 0)
    local s = Movers.ANCHOR_SIGN[at]
    local x = ax - s[1] * (e.frame:GetWidth() or 0) * r / 2
    local y = ay - s[2] * (e.frame:GetHeight() or 0) * r / 2
    return at, ax, ay, x, y, on[1]
end

local padLift = {} -- [key] = how far up a piece never moved starts in controller mode (Movers.PadLift)

function Movers.DefaultSpot(key, sw, sh)
    local at, ax, ay, x, y, side = rawSpot(key, sw, sh)
    if not at then return nil end
    local up = padLift[key] or 0
    return at, ax, ay + up, x, y + up, side
end

-- A piece's size as drawn now, in UIParent units (a proxy's as its handle
-- shows it), or nil for a key nothing registered.
function Movers.SizeOf(key)
    local e = entries[key]
    if not e then return nil end
    local w, h
    if e.size then w, h = e.size() end
    if not (w and h) then
        local r = ratio(e.frame)
        local s = Movers.Scalable(key) and Movers.Scale(key) or 1
        w = math.max((e.frame:GetWidth() or 0) * r, (e.minW or 0) * s)
        h = math.max((e.frame:GetHeight() or 0) * r, (e.minH or 0) * s)
    end
    return w, h
end

-- Every piece's key, in the order they were registered.
function Movers.Keys()
    local out = {}
    for i, key in ipairs(order) do out[i] = key end
    return out
end

function Movers.Apply(key)
    local e = entries[key]
    if e.proxy then
        if Movers.Scalable(key) then DUI.AfterCombat(function() applyScale(e) end, "mover:" .. key) end
        return
    end
    -- Attached to another frame (suspended): its area places it, but it still
    -- takes the master Scale.
    if e.suspended then
        DUI.AfterCombat(function() applyScale(e) end, "mover:" .. key)
        return
    end
    DUI.AfterCombat(function()
        local f = e.frame
        applyScale(e)
        local saved = savedAt(key)
        local up = saved and 0 or padLift[key] or 0
        saved = saved or Movers.DEFAULTS[key]
        -- Where it goes, in UIParent units; the controller lift (none for a
        -- spot placed by hand) is added once, below, whichever way it's given.
        local point, rel, relPoint, x, y
        if saved and saved.at and finite(saved.ax) and finite(saved.ay) then
            point, rel, relPoint, x, y = saved.at, UIParent, "CENTER", saved.ax, saved.ay
        elseif saved then
            point, rel, relPoint, x, y = "CENTER", UIParent, "CENTER", saved[1], saved[2]
        else
            local d = e.default
            if type(d) == "function" then d = d() end
            rel = d[2]
            if type(rel) == "string" then rel = _G[rel] end
            -- A default hung off the screen counts from the play area's edges.
            x = d[4] or 0
            if rel == nil or rel == UIParent then x = Movers.AreaX(d[3], x) end
            -- The default's offsets are in UIParent units too, regardless of size.
            point, rel, relPoint, y = d[1], rel or UIParent, d[3], d[5] or 0
        end
        local r = ratio(f)
        f:ClearAllPoints()
        f:SetPoint(point, rel, relPoint, x / r, (y + up) / r)
        DUI.Fire("MoverApplied", key)
    end, "mover:" .. key)
end

-- Controller mode: the game's controller bars (GamepadMainActionBarFrame)
-- take the bottom middle of the screen. While they show (Pad.Features),
-- every piece never moved by hand that would sit on them
-- starts higher, all by the same amount so what was stacked
-- stays stacked, and so does anything those then land on. Pieces wider than
-- the bars run along the screen's edge and stay, and so do pieces that hide
-- in controller mode (Daylight UI's action bars, registered with padHidden). A piece the player
-- placed is never moved.
Movers.PAD_GAP = 8

-- The game's controller bars, in the same units and from the same center as
-- the defaults, or nil while there are none on screen. Their size is fixed
-- (656x202 in the game's MainActionBarFrame.xml): a vehicle, a possess or
-- override bar and the special bar swap the buttons inside the same frame,
-- so only Edit Mode moves or scales it (EDIT_MODE_LAYOUTS_UPDATED, below).
local function padBars()
    local bars = _G.GamepadMainActionBarFrame
    if not (DUI.Pad and DUI.Pad.Features()) or type(bars) ~= "table" or not bars:IsShown() then return nil end
    local l, r, t, b = bars:GetLeft(), bars:GetRight(), bars:GetTop(), bars:GetBottom()
    if not (finite(l) and finite(r) and finite(t) and finite(b)) then return nil end
    local k = ratio(bars)
    local cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local box = { l = l * k - cx, r = r * k - cx, t = t * k - cy, b = b * k - cy }
    -- Daylight UI's controller bars in another layout than the game's give the
    -- box they take instead, from the game bars' middle (PadBars.TightBox).
    if Movers.PadBox then
        local bl, br, bb, bt = Movers.PadBox()
        if bl then
            local mx, my = (box.l + box.r) / 2, (box.b + box.t) / 2
            return { l = mx + bl, r = mx + br, b = my + bb, t = my + bt }
        end
    end
    return box
end

-- The game's controller bars' box, for pieces placed outside the movers (the
-- controller roll window, GameMovers).
Movers.PadBars = padBars

local function overlaps(a, b)
    return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t
end

-- Each piece that starts higher in controller mode, and by how much.
function Movers.PadLift()
    local bars = padBars()
    if not bars then return {} end
    local boxes = {}
    for _, key in ipairs(order) do
        local at, _, _, x, y = rawSpot(key)
        local e = entries[key]
        if at and not savedAt(key) and not (e and e.padHidden) then
            local w, h = Movers.SizeOf(key)
            if w and h and w > 0 and h > 0 and w <= bars.r - bars.l then
                boxes[key] = { l = x - w / 2, r = x + w / 2, b = y - h / 2, t = y + h / 2 }
            end
        end
    end
    local low
    for _, box in pairs(boxes) do
        if overlaps(box, bars) and (not low or box.b < low) then low = box.b end
    end
    if not low then return {} end
    local up = bars.t + Movers.PAD_GAP - low
    if up <= 0 then return {} end
    local lifted, changed = {}, true
    for key, box in pairs(boxes) do
        if overlaps(box, bars) then lifted[key] = up end
    end
    -- What the lifted pieces now land on goes up with them.
    while changed do
        changed = false
        for key, box in pairs(boxes) do
            if not lifted[key] then
                for other in pairs(lifted) do
                    local o = boxes[other]
                    if overlaps(box, { l = o.l, r = o.r, b = o.b + up, t = o.t + up }) then
                        lifted[key], changed = up, true
                        break
                    end
                end
            end
        end
    end
    return lifted
end

-- Works the lift out again and moves each piece whose lift changed.
function Movers.RefreshPadLift()
    local was = padLift
    padLift = {}
    local now = Movers.PadLift()
    padLift = now
    for key in pairs(entries) do
        if (was[key] or 0) ~= (now[key] or 0) then Movers.Apply(key) end
    end
end

DUI.On("PadChanged", function() C_Timer.After(0, Movers.RefreshPadLift) end)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() C_Timer.After(0, Movers.RefreshPadLift) end)
DUI.RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", function() C_Timer.After(0, Movers.RefreshPadLift) end)

-- Sets one piece's own size, rounded to a step and clamped to MIN-MAX (1 is
-- stored as nil). The piece is redrawn right away.
function Movers.SetPieceScale(key, v)
    if not Movers.Scalable(key) then return end
    v = math.floor(math.max(Movers.MIN, math.min(Movers.MAX, v)) / Movers.STEP + 0.5) * Movers.STEP
    if math.abs(v - 1) < 0.001 then v = nil end
    pieceScales()[key] = v
    DUI.DB.Keep()
    Movers.Apply(key)
    local h = handles[key]
    if h and h:IsShown() then Movers.PlaceHandle(entries[key], h) end
end

-- Frames of ours with no handle of their own (a pop-up, a card, a banner)
-- that should still follow the master Scale, now and on every style change,
-- out of combat. own() optionally returns an extra size on top.
local followers = {}
local function applyFollower(f, own)
    local s = Movers.Scale() * (type(own) == "function" and (tonumber(own()) or 1) or 1)
    if math.abs((f:GetScale() or 1) - s) > 0.001 then f:SetScale(s) end
end

function Movers.FollowScale(frame, own)
    followers[frame] = own or true
    DUI.AfterCombat(function() applyFollower(frame, own) end)
end

function Movers.ApplyAll()
    for _, key in ipairs(order) do Movers.Apply(key) end
    DUI.AfterCombat(function()
        for f, own in pairs(followers) do applyFollower(f, own) end
    end, "mover:followers")
end

-- The frame a mover's handle stands for: the frame itself, or for a proxy
-- (one the game places), the handle standing in for it.
local function moverFrame(e)
    return e.proxy and handles[e.key] or e.frame
end

-- Where a mover's frame is right now, as an unsnapped CENTER offset from
-- UIParent's CENTER in UIParent units, the same numbers Save() stores.
local function liveOffset(f)
    local cx, cy = f:GetCenter()
    if not cx then return nil end
    local r = ratio(f)
    return cx * r - UIParent:GetWidth() / 2, cy * r - UIParent:GetHeight() / 2
end

-- Moves a following proxy's real frame to (x, y), a CENTER offset from
-- UIParent's CENTER. Out of combat only, since the game's bars are protected.
local function place(f, x, y)
    local r = ratio(f)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", x / r, y / r)
end

local function follow(e, x, y)
    if e.onDrag then DUI.SafeCall(e.onDrag, x, y) end
    if not e.follow or InCombatLockdown() then return end
    -- The game hangs some bars off others (bar 1 off bar 2), so pin the other
    -- following frames where they are to keep them from coming along.
    for _, key in ipairs(order) do
        local o = entries[key]
        if o ~= e and o.follow then
            local ox, oy = liveOffset(o.frame)
            if ox then place(o.frame, ox, oy) end
        end
    end
    place(e.frame, x, y)
end

-- A mover's current position in the same terms as Movers.Positions()[key]:
-- a CENTER offset from UIParent's CENTER. Nil while it can't be read (the
-- frame isn't on screen yet).
function Movers.Position(key)
    local e = entries[key]
    if not e then return nil end
    return liveOffset(moverFrame(e))
end

-- Groups. Pieces in a group (general.frameGroups[key] = its number) move
-- together by any of them: a drag, a nudge or typed X/Y. A group isn't an
-- anchor. Each piece keeps its own saved spot, so it can leave a group right
-- where it is.

local function pieceGroups()
    local g = DUI.DB.General()
    if type(g.frameGroups) ~= "table" then g.frameGroups = {} end
    return g.frameGroups
end

function Movers.GroupOf(key) return pieceGroups()[key] end

-- Locked pieces (general.frameLocks[key] = true) stay put in unlock mode: their
-- handle can't be dragged, nudged or reset, and it sits under the other handles,
-- so one hidden beneath it can be reached. Moving its group still carries it.
local function pieceLocks()
    local g = DUI.DB.General()
    if type(g.frameLocks) ~= "table" then g.frameLocks = {} end
    return g.frameLocks
end

function Movers.Locked(key) return pieceLocks()[key] == true end

-- The pieces in a group, in registration order.
function Movers.Members(group)
    local out, all = {}, pieceGroups()
    for _, key in ipairs(order) do
        if all[key] == group then out[#out + 1] = key end
    end
    return out
end

-- The groups in use, lowest first.
function Movers.Groups()
    local seen, out = {}, {}
    for _, g in pairs(pieceGroups()) do
        if not seen[g] then seen[g] = true; out[#out + 1] = g end
    end
    table.sort(out)
    return out
end

function Movers.NewGroup()
    local g, used = 1, {}
    for _, n in ipairs(Movers.Groups()) do used[n] = true end
    while used[g] do g = g + 1 end
    return g
end

-- A group left with one piece is no longer a group.
local function tidyGroups()
    local all = pieceGroups()
    for _, g in ipairs(Movers.Groups()) do
        local m = Movers.Members(g)
        if #m == 1 then all[m[1]] = nil end
    end
end

function Movers.SetGroup(key, group)
    if not entries[key] then return end
    pieceGroups()[key] = group
    if group == nil then tidyGroups() end
    Movers.PaintGroups()
end

-- key joins (or leaves) owner's group. owner starts a new one if it has none.
function Movers.ToggleInGroup(owner, key)
    if owner == key or not (entries[owner] and entries[key]) then return end
    local all = pieceGroups()
    local g = all[owner]
    if g and all[key] == g then
        return Movers.SetGroup(key, nil)
    end
    if not g then
        g = Movers.NewGroup()
        all[owner] = g
    end
    Movers.SetGroup(key, g)
end

-- Before a piece moves, record where its group stands so each member can
-- follow by the same distance (store, moveCrew). Positions are read once here.
local function mark(e)
    e.crew, e.from = nil, nil
    local g = pieceGroups()[e.key]
    local x, y
    if g then x, y = liveOffset(moverFrame(e)) end
    if not x then return end
    local crew = {}
    for _, key in ipairs(Movers.Members(g)) do
        local o = entries[key]
        local f = o ~= e and not o.suspended and moverFrame(o)
        local ox, oy
        if f then ox, oy = liveOffset(f) end
        if ox then crew[#crew + 1] = { o, ox, oy } end
    end
    if crew[1] then e.crew, e.from = crew, { x, y } end
end

-- Moves the rest of the group live while the piece moves. Nothing saved yet.
local function moveCrew(e, x, y)
    if not e.crew or InCombatLockdown() then return end
    local dx, dy = x - e.from[1], y - e.from[2]
    for _, c in ipairs(e.crew) do
        local f = moverFrame(c[1])
        if f then place(f, c[2] + dx, c[3] + dy) end
        follow(c[1], c[2] + dx, c[3] + dy)
    end
end

-- Writes a mover's spot (a CENTER offset in UIParent units) and places the
-- frame there. The rest of its group moves the same distance.
local function store(e, x, y)
    x = DUI.Pixel.Snap(UIParent, x)
    y = DUI.Pixel.Snap(UIParent, y)
    local pos = { x, y }
    local at = Movers.Corner(e.key)
    if not e.proxy and at ~= "CENTER" then
        local r = ratio(e.frame)
        local ax, ay = Movers.PointOf(at, x, y, (e.frame:GetWidth() or 0) * r, (e.frame:GetHeight() or 0) * r)
        pos.at, pos.ax, pos.ay = at, DUI.Pixel.Snap(UIParent, ax), DUI.Pixel.Snap(UIParent, ay)
    end
    DUI.DB.Positions()[e.key] = pos
    DUI.DB.Keep()
    if e.proxy then
        -- Onto the saved (snapped) spot, as other frames land on theirs.
        if handles[e.key] then Movers.PlaceHandle(e, handles[e.key]) end
        follow(e, x, y)
        if e.onMoved then e.onMoved(e.key) end
    else
        Movers.Apply(e.key)
    end
    local crew, from = e.crew, e.from
    e.crew, e.from = nil, nil
    if crew then
        local dx, dy = x - from[1], y - from[2]
        for _, c in ipairs(crew) do store(c[1], c[2] + dx, c[3] + dy) end
    end
    Movers.ShowSpot()
end

-- The nearest grid line to an offset from the screen's center (grid lines run
-- through the center, Movers.GRID apart).
function Movers.OnGrid(v)
    return math.floor(v / Movers.GRID + 0.5) * Movers.GRID
end

-- A spot the player moves a piece to stays inside a narrower play area: its
-- center x is held so the whole piece is in (a piece wider than the area sits
-- in its middle). At full width nothing is held, as before.
local function holdIn(e, x)
    local half = Movers.Width() / 2
    if UIParent:GetWidth() / 2 - half < 0.5 then return x end
    local w = Movers.SizeOf(e.key) or 0
    local room = half - w / 2
    if room <= 0 then return 0 end
    return math.max(-room, math.min(room, x))
end

-- Saves (x, y), a CENTER offset, on the grid unless exact.
local function saveAt(e, x, y, exact)
    if DUI.DB.General().gridSnap and not exact then
        x, y = Movers.OnGrid(x), Movers.OnGrid(y)
    end
    store(e, holdIn(e, x), y)
end

-- exact keeps the position as is, off the grid (a nudge or typed position).
function Movers.Save(key, exact)
    local e = entries[key]
    local x, y = liveOffset(moverFrame(e))
    if not x then return end
    saveAt(e, x, y, exact)
end

-- Puts a piece at (x, y), a CENTER offset, the way a move by hand saves it,
-- without holding it in the play area (the play area's own Bring in does that
-- sum itself). A locked piece stays.
function Movers.MoveTo(key, x, y)
    local e = entries[key]
    if not e or Movers.Locked(key) then return end
    store(e, x, y)
end

-- Nudges a mover by exactly one physical screen pixel (whatever the frame's
-- own scale), then saves through Movers.Save, the same path dragging uses.
function Movers.Nudge(key, dx, dy)
    local e = entries[key]
    if not e or Movers.Locked(key) then return end
    loosen(e)
    local f = moverFrame(e)
    local cx, cy = f:GetCenter()
    if not cx then return end
    mark(e)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx + DUI.Pixel.Px(f, dx), cy + DUI.Pixel.Px(f, dy))
    Movers.Save(key, true)
end

-- Sets a mover's exact position (a CENTER offset from UIParent's CENTER, as
-- Movers.Position returns and positions[key] stores), then saves through
-- Movers.Save.
function Movers.SetExact(key, x, y)
    local e = entries[key]
    if not e or Movers.Locked(key) then return end
    loosen(e)
    local f = moverFrame(e)
    mark(e)
    local r = ratio(f)
    x = holdIn(e, x)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", x / r, y / r)
    Movers.Save(key, true)
end

-- Picks the point that stays put. The piece doesn't move.
function Movers.SetCorner(key, at)
    local e = entries[key]
    if not (Movers.Cornerable(key) and Movers.ANCHOR_SIGN[at]) then return end
    local x, y = Movers.Position(key)
    pieceAnchors()[key] = at ~= (e.corner or "CENTER") and at or nil
    if e.onCorner then
        e.onCorner(key)
    elseif x then
        store(e, x, y)
    end
end

-- Changes the point a piece is pinned by until the player picks one
-- (opts.corner), e.g. a panel that now grows the other way. It doesn't move:
-- a spot saved by another point (an old CENTER save, the previous corner) is
-- re-saved by this one where it is now. A point the player picked is kept.
function Movers.SetPin(key, at)
    local e = entries[key]
    if not (e and not e.proxy and Movers.ANCHOR_SIGN[at]) then return end
    local picked = pieceAnchors()[key] ~= nil
    e.corner = at
    if picked then return end
    local saved = savedAt(key)
    if saved and (saved.at or "CENTER") ~= at then
        local x, y = Movers.Position(key)
        if x then store(e, x, y) end
    end
end

-- Magnet: while dragging, edges and centers line up with other frames

Movers.MAGNET = 8 -- how close, in UIParent units, before a snap

-- One axis: each of the dragged frame's three lines (low edge, center, high
-- edge) against each of every other frame's. Flush (its low edge on their
-- high one, or the reverse) beats aligned on a tie, then the nearer frame
-- wins. Returns the move and the line it lands on, or nil.
local function snapAxis(mine, others, lines, range, centreOf, myCentre)
    local bestD, bestFlush, bestNear, bestTo
    for _, o in ipairs(others) do
        local theirs = lines(o)
        local ox, oy = centreOf(o)
        local near = (ox - myCentre[1]) ^ 2 + (oy - myCentre[2]) ^ 2
        for i = 1, 3 do
            for j = 1, 3 do
                local d = theirs[j] - mine[i]
                local ad = math.abs(d)
                if ad <= range then
                    local flush = (i == 1 and j == 3) or (i == 3 and j == 1)
                    local better = bestD == nil or ad < math.abs(bestD) - 1e-6
                    if not better and math.abs(ad - math.abs(bestD)) <= 1e-6 then
                        better = (flush and not bestFlush) or (flush == bestFlush and near < bestNear)
                    end
                    if better then bestD, bestFlush, bestNear, bestTo = d, flush, near, theirs[j] end
                end
            end
        end
    end
    return bestD, bestTo
end

local function centreOf(o) return (o.l + o.r) / 2, (o.b + o.t) / 2 end

function Movers.Magnet(rect, others, range)
    range = range or Movers.MAGNET
    local me = { centreOf(rect) }
    local dx, gx = snapAxis({ rect.l, me[1], rect.r }, others,
        function(o) return { o.l, (o.l + o.r) / 2, o.r } end, range, centreOf, me)
    local dy, gy = snapAxis({ rect.b, me[2], rect.t }, others,
        function(o) return { o.b, (o.b + o.t) / 2, o.t } end, range, centreOf, me)
    return dx, dy, gx, gy
end

local function shiftDown() return type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true end

-- A frame's rectangle in UIParent units, or nil while it isn't placed.
local function rectOf(f)
    local cx, cy = f:GetCenter()
    if not cx then return nil end
    local r = ratio(f)
    local w, h = (f:GetWidth() or 0) * r / 2, (f:GetHeight() or 0) * r / 2
    cx, cy = cx * r, cy * r
    return { l = cx - w, r = cx + w, b = cy - h, t = cy + h }
end

-- The rectangle a piece shows on screen: its frame's (or, dragged, its
-- handle's), stretched to opts.seen.
local function seenRect(e, f)
    local rect = rectOf(f)
    local seen = rect and e.seen and e.seen()
    local from, to = seen and rectOf(e.frame), seen and rectOf(seen)
    if not (from and to) then return rect end
    return { l = rect.l + to.l - from.l, r = rect.r + to.r - from.r,
             b = rect.b + to.b - from.b, t = rect.t + to.t - from.t }
end

-- Every other frame with a handle up, plus the screen's center lines and the
-- play area's edges (so a frame can go right into a corner).
local function otherRects(key, crew)
    local out, skip = {}, {}
    for _, c in ipairs(crew or {}) do skip[c[1].key] = true end
    for _, k in ipairs(order) do
        local e, h = entries[k], handles[k]
        if k ~= key and not skip[k] and h and h:IsShown() and not e.suspended then
            local rect = seenRect(e, moverFrame(e))
            if rect then out[#out + 1] = rect end
        end
    end
    local cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local half = Movers.Width() / 2
    out[#out + 1] = { l = cx, r = cx, b = cy, t = cy }
    out[#out + 1] = { l = cx - half, r = cx + half, b = 0, t = cy * 2 }
    return out
end

-- Every registered frame on screen now (with or without handles) as rects in
-- UIParent units, plus the screen's center. The CDM editor's pieces snap to
-- these.
function Movers.FrameRects()
    local out = {}
    for _, k in ipairs(order) do
        local e = entries[k]
        if not e.suspended and e.frame:IsVisible() then
            local rect = seenRect(e, e.frame)
            if rect and rect.r > rect.l then out[#out + 1] = rect end
        end
    end
    local cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    out[#out + 1] = { l = cx, r = cx, b = cy, t = cy }
    return out
end

-- The snap a dragged mover would take now, or nil (Shift held). mover: what
-- the mouse is moving (the handle).
local function snapFor(e, others, mover)
    if shiftDown() then return nil end
    local rect = seenRect(e, mover or moverFrame(e))
    if not rect then return nil end
    return Movers.Magnet(rect, others)
end

-- Guide lines: at most one per direction, spanning the screen, in the accent.
-- They have their own frame since the grid's is hidden while Snap to grid is off.
local guides
local function guideLines()
    if not guides then
        guides = CreateFrame("Frame", nil, UIParent)
        guides:SetAllPoints(UIParent)
        guides:SetFrameStrata("FULLSCREEN_DIALOG")
        guides:EnableMouse(false)
        guides.v = guides:CreateTexture(nil, "OVERLAY")
        guides.h = guides:CreateTexture(nil, "OVERLAY")
        guides.v:Hide(); guides.h:Hide()
    end
    return guides.v, guides.h
end

function Movers.Guides() return guideLines() end

function Movers.ShowGuides(gx, gy)
    if not (gx or gy) and not guides then return end
    local v, hz = guideLines()
    local px = DUI.Pixel.Unit(guides)
    if gx then
        if not v:IsShown() then DUI.Style.PaintAccent(v, 0.9) end
        v:ClearAllPoints()
        v:SetPoint("BOTTOMLEFT", guides, "BOTTOMLEFT", gx - px / 2, 0)
        v:SetSize(px, UIParent:GetHeight())
        v:Show()
    else
        v:Hide()
    end
    if gy then
        if not hz:IsShown() then DUI.Style.PaintAccent(hz, 0.9) end
        hz:ClearAllPoints()
        hz:SetPoint("BOTTOMLEFT", guides, "BOTTOMLEFT", 0, gy - px / 2)
        hz:SetSize(UIParent:GetWidth(), px)
        hz:Show()
    else
        hz:Hide()
    end
end

-- Dragging moves the handle, never the frame itself: the frame is put under
-- the handle with a plain SetPoint each frame, the way a following proxy's
-- is. A player frame handed to the game's own StartMoving vanished at the
-- start of the drag, its handle with it, and stayed gone. So before a drag
-- the handle comes off the frame and stands on its own, the same size.
local function liftHandle(e, h)
    if e.proxy then return end
    local x, y = liveOffset(h)
    local w, hh = Movers.SizeOf(e.key)
    if not (x and w and hh and w > 0 and hh > 0) then return end
    local r = ratio(h)
    h:ClearAllPoints()
    h:SetSize(w / r, hh / r)
    h:SetPoint("CENTER", UIParent, "CENTER", x / r, y / r)
end

-- Puts the frame where its handle is now (out of combat: the frame may be protected).
local function underHandle(e, h, x, y)
    if e.proxy or InCombatLockdown() then return end
    if not x then x, y = liveOffset(h) end
    if x then place(e.frame, x, y) end
end

-- A drop: saved where the handle was let go (where the frame is, if the
-- handle can't say), then the handle hangs over its frame again. A drop with
-- no spot to read puts the frame back on its own spot, so a drag never leaves
-- a frame where it can't be seen.
local function drop(e, h)
    local x, y = liveOffset(h)
    if not x and not e.proxy then x, y = liveOffset(e.frame) end
    if x then
        saveAt(e, x, y)
    elseif not e.proxy then
        Movers.Apply(e.key)
        for _, c in ipairs(e.crew or {}) do
            if not c[1].proxy then Movers.Apply(c[1].key) end
        end
        e.crew, e.from = nil, nil
    end
    if not e.proxy then Movers.PlaceHandle(e, h) end
end

-- A drop with a guide lit: glide the rest of the way quickly (moving the frame
-- each step, out of combat, which unlock mode already is), then save exactly
-- there, off the grid, with a soft tick. Grabbing it mid-glide cancels the
-- glide.
local function glide(e, h, mover, dx, dy)
    local x0, y0 = liveOffset(mover)
    local cx, cy = mover:GetCenter()
    if not (x0 and cx) then drop(e, h); return end
    local r = ratio(mover)
    local token = {}
    h.glide = token
    DUI.Motion.Tween("mover:" .. e.key, 0, 1, DUI.Motion.FAST, function(p)
        if h.glide ~= token or InCombatLockdown() then return end
        mover:ClearAllPoints()
        mover:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx + dx * p / r, cy + dy * p / r)
        underHandle(e, h, x0 + dx * p, y0 + dy * p)
        follow(e, x0 + dx * p, y0 + dy * p)
        moveCrew(e, x0 + dx * p, y0 + dy * p)
        Movers.ShowSpot()
    end, function()
        if h.glide ~= token then return end
        h.glide = nil
        store(e, holdIn(e, x0 + dx), y0 + dy)
        if not e.proxy then Movers.PlaceHandle(e, h) end
        if DUI.Sound then DUI.Sound.Play("snap") end
    end)
end

function Movers.Reset(key)
    local e = entries[key]
    DUI.DB.Positions()[key] = nil
    pieceScales()[key] = nil
    pieceAnchors()[key] = nil
    -- Back on its default: in controller mode that may be above the controller bars.
    if DUI.Pad and DUI.Pad.On() then Movers.RefreshPadLift() end
    if e.proxy then
        Movers.Apply(key)
        if e.home then
            local x, y = e.home()
            if x then follow(e, x, y) end
        end
        if e.onMoved then e.onMoved(key) end
        -- After onMoved: a frame the game has put back on its own spot tells where
        -- its handle stands.
        if handles[key] then Movers.PlaceHandle(e, handles[key]) end
    else
        local x0, y0
        if Movers.unlocked and not InCombatLockdown() and DUI.Motion.On() then
            x0, y0 = liveOffset(e.frame)
        end
        Movers.Apply(key)
        -- Reset in unlock mode: it glides home from where it was, its handle with it,
        -- then gets anchored exactly as placed.
        local x1, y1
        if x0 then x1, y1 = liveOffset(e.frame) end
        if x1 and (math.abs(x1 - x0) > 0.5 or math.abs(y1 - y0) > 0.5) then
            DUI.Motion.Tween("mover:" .. key, 0, 1, DUI.Motion.NORMAL, function(p)
                local h = handles[key]
                if InCombatLockdown() or p >= 1 or (h and h.moving) then return end
                place(e.frame, x0 + (x1 - x0) * p, y0 + (y1 - y0) * p)
                Movers.ShowSpot()
            end, function()
                local h = handles[key]
                if not (h and h.moving) then Movers.Apply(key) end
                Movers.ShowSpot()
            end)
        end
    end
    Movers.ShowSpot()
end

-- Things placed outside the movers (the world map) get reset too.
Movers.onResetAll = {}

function Movers.ResetAll()
    for _, key in ipairs(order) do Movers.Reset(key) end
    for _, fn in ipairs(Movers.onResetAll) do fn() end
end

-- Unlock mode

-- A proxy's handle stands at its saved position (or over the frame), sized
-- like the frame. Others simply cover their frame. With live, a following
-- frame on screen gets its handle right over wherever the game actually put
-- it (it can sit off its saved spot due to the game's rounding and scale, or
-- a layout not reloaded yet). Used on unlock.
function Movers.PlaceHandle(e, h, live)
    h:ClearAllPoints()
    if not e.proxy then
        h:SetAllPoints(e.frame)
        return
    end
    local r = ratio(e.frame)
    -- The minimum sizes stand in for a frame that isn't up yet, drawn at the piece's size too.
    local s = Movers.Scalable(e.key) and Movers.Scale(e.key) or 1
    local w, hh
    if e.size then w, hh = e.size() end
    if not (w and hh) then
        w, hh = math.max(e.frame:GetWidth() * r, (e.minW or 0) * s), math.max(e.frame:GetHeight() * r, (e.minH or 0) * s)
    end
    h:SetSize(w, hh)
    local saved = savedAt(e.key)
    local x, y
    if live and e.follow and e.frame:IsVisible() then
        x, y = liveOffset(e.frame)
    end
    if not x then
        if saved then
            x, y = saved[1], saved[2]
        elseif e.home then
            x, y = e.home()
        end
    end
    if x then
        h:SetPoint("CENTER", UIParent, "CENTER", x, y)
    else
        local cx, cy = e.frame:GetCenter()
        cx, cy = (cx or 0) * r, (cy or 0) * r
        h:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    end
end

local editor -- the mover editor (below)

-- Shows each visible handle's group.
function Movers.PaintGroups()
    for key, h in pairs(handles) do
        local g = pieceGroups()[key]
        h.groupTag:SetText(g and string.format(L["G%d"], g) or "")
        DUI.Style.InkText(h.groupTag, "pop")
    end
end

local function makeHandle(e)
    local h = CreateFrame("Frame", nil, UIParent)
    h:SetFrameStrata("DIALOG")
    h:SetMovable(true)
    h:SetClampedToScreen(true)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    DUI.Style.Shell(h, { bgAlpha = 0.55 })
    -- The accent tint, repainted every time handles appear (Unlock) so a newly
    -- picked accent shows.
    local tint = h:CreateTexture(nil, "ARTWORK")
    tint:SetAllPoints(h)
    tint:SetColorTexture(1, 1, 1, 1)
    h.tint = tint
    local label = DUI.Style.Text(h, DUI.Style.SIZE.small, "CENTER")
    label:SetPoint("CENTER", h, "CENTER", 0, 0)
    label:SetText(L[e.label])
    DUI.Style.InkText(label, "VALUE")
    -- Its group's number, in the corner.
    h.groupTag = DUI.Style.Text(h, DUI.Style.SIZE.tiny, "RIGHT")
    h.groupTag:SetPoint("TOPRIGHT", h, "TOPRIGHT", -3, -2)
    h.lock = h:CreateTexture(nil, "OVERLAY")
    h.lock:SetTexture(DUI.MEDIA .. "ui-lock.png")
    h.lock:SetSize(Movers.LOCK_ICON, Movers.LOCK_ICON)
    h.lock:SetPoint("TOPLEFT", h, "TOPLEFT", 3, -3)
    h.lock:Hide()
    -- The mouse moves the handle; the frame follows it (liftHandle).
    local mover = h
    -- A plain click opens the editor and a drag moves the frame and saves. The
    -- game never starts a drag for a click that doesn't move, so a click is told
    -- apart on mouse-up by whether a drag began.
    h:SetScript("OnMouseDown", function() h.dragging = false end)
    h:SetScript("OnDragStart", function()
        h.dragging = true
        if Movers.Locked(e.key) then return end
        loosen(e)
        h.moving = true
        h.glide = nil
        mark(e)
        liftHandle(e, h)
        mover:StartMoving()
        -- Snapping to other frames: their positions are read once here.
        h.others = DUI.DB.General().magnet ~= false and otherRects(e.key, e.crew) or nil
        -- The frame (or a following proxy's real frame) tracks the handle as it
        -- moves, the rest of a group follows the piece, and the magnet's guides
        -- show the snap it would take. Only while dragging.
        h:SetScript("OnUpdate", function()
            local x, y = liveOffset(h)
            if x then
                underHandle(e, h, x, y)
                if e.follow or e.onDrag then follow(e, x, y) end
                if e.crew then moveCrew(e, x, y) end
                Movers.ShowSpot()
            end
            if h.others then
                local _, _, gx, gy = snapFor(e, h.others, mover)
                Movers.ShowGuides(gx, gy)
            end
        end)
    end)
    h:SetScript("OnDragStop", function()
        if Movers.Locked(e.key) then return end
        h.moving = nil
        h:SetScript("OnUpdate", nil)
        mover:StopMovingOrSizing()
        mover:SetUserPlaced(false)
        underHandle(e, h)
        local dx, dy
        if h.others then dx, dy = snapFor(e, h.others, mover) end
        h.others = nil
        Movers.ShowGuides(nil, nil)
        if dx or dy then glide(e, h, mover, dx or 0, dy or 0) else drop(e, h) end
    end)
    -- The wheel sizes the piece, and the label briefly shows the size.
    if Movers.Scalable(e.key) then
        h:EnableMouseWheel(true)
        h:SetScript("OnMouseWheel", function(_, delta)
            if InCombatLockdown() or h.moving then return end
            Movers.SetPieceScale(e.key, Movers.PieceScale(e.key) + (delta > 0 and Movers.STEP or -Movers.STEP))
            label:SetText(string.format(L["%s %d%%"], L[e.label], math.floor(Movers.PieceScale(e.key) * 100 + 0.5)))
            local token = {}
            h.sizeShown = token
            C_Timer.After(1.2, function()
                if h.sizeShown == token then label:SetText(L[e.label]) end
            end)
        end)
    end
    h:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            if not Movers.Locked(e.key) then Movers.Reset(e.key) end
        elseif button == "LeftButton" and not h.dragging then
            local Ctrl = type(IsControlKeyDown) == "function" and IsControlKeyDown() == true
            local Alt = type(IsAltKeyDown) == "function" and IsAltKeyDown() == true
            if Alt then
                Movers.CycleUnder(e.key)
            elseif Ctrl and editor and editor.key and editor.key ~= e.key and DUI.Motion.Shown(editor) then
                Movers.ToggleInGroup(editor.key, e.key)
                Movers.RefreshEditor()
                if DUI.Sound then DUI.Sound.Play("snap") end
            else
                Movers.OpenEditor(e.key)
            end
        end
    end)
    return h
end

-- Pooled line textures. Takes the next free one from grid.lines and only
-- creates one when the pool runs out, so rebuilding never grows unbounded.
local function nextLine(n)
    local t = grid.lines[n]
    if not t then
        t = grid:CreateTexture(nil, "BACKGROUND")
        grid.lines[n] = t
    end
    t:Show()
    return t
end

local function layoutGrid()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local cx, cy, step = w / 2, h / 2, Movers.GRID
    local line = DUI.Pixel.Unit(grid)
    local n = 0
    -- Lines only across the play area: the shade covers the rest.
    local half = Movers.Width() / 2
    for x = cx - math.floor(half / step) * step, cx + half, step do
        n = n + 1
        local t = nextLine(n)
        t:ClearAllPoints()
        t:SetColorTexture(1, 1, 1, math.abs(x - cx) < 0.5 and 0.35 or 0.08)
        t:SetPoint("TOPLEFT", grid, "TOPLEFT", x, 0)
        t:SetSize(line, h)
    end
    for y = cy % step, h, step do
        n = n + 1
        local t = nextLine(n)
        t:ClearAllPoints()
        t:SetColorTexture(1, 1, 1, math.abs(y - cy) < 0.5 and 0.35 or 0.08)
        t:SetPoint("BOTTOMLEFT", grid, "BOTTOMLEFT", cx - half, y)
        t:SetSize(half * 2, line)
    end
    for i = n + 1, #grid.lines do grid.lines[i]:Hide() end
    gridDirty = false
end

-- Others who want the grid besides unlock mode (the cooldown layout editor).
local gridHolds = {}

local function gridWanted()
    return DUI.DB.General().gridSnap and (Movers.unlocked or next(gridHolds) ~= nil) and true or false
end

local function showGrid(show)
    if not grid then
        grid = CreateFrame("Frame", nil, UIParent)
        grid:SetAllPoints(UIParent)
        grid:SetFrameStrata("BACKGROUND")
        grid.lines = {}
    end
    if not show then
        grid:Hide()
        return
    end
    if gridDirty then layoutGrid() end
    grid:Show()
end

-- The grid shows while unlock mode or a holder wants it and Snap to grid is
-- on. key identifies the holder (the CDM editor holds it while open).
function Movers.HoldGrid(key, on)
    gridHolds[key] = on and true or nil
    showGrid(gridWanted())
end

function Movers.Grid() return grid end

-- The mover editor. Clicking a handle without dragging opens this small
-- window for that one frame. One window, reused for whichever frame was
-- clicked last.

-- Where a piece's settings live (the editor's Options button): its options
-- page and a setting to jump to. Unit frames and bars go by key; the rest are
-- listed.
Movers.OPTIONS = {
    chat = { "Chat.chat" }, tooltip = { "Tooltip.tooltip" },
    infopanel = { "InfoPanel.panel" }, ["infopanel.xp"] = { "InfoPanel.xp" },
    ["infopanel.meter"] = { "InfoPanel.meter" }, ["infopanel.meter.*"] = { "InfoPanel.meter" },
    ["infopanel.threat"] = { "InfoPanel.meter" }, ["infopanel.tracker"] = { "InfoPanel.tracker" },
    ["quests.tracker"] = { "Quests.tracker" }, ["quests.arrow"] = { "Quests.navigation" },
    ["buffs.buff"] = { "Buffs.buffs" }, ["buffs.debuff"] = { "Buffs.debuffs" }, ["qol.loot"] = { "QoL.loot" },
    ["unitframes.playerCastbar"] = { "UnitFrames.player", "playerCastbar.at" },
    ["unitframes.targetCastbar"] = { "UnitFrames.target", "targetCastbar.at" },
    ["unitframes.focusCastbar"] = { "UnitFrames.focus", "focusCastbar.at" }, ["unitframes.swing"] = { "UnitFrames.swing" },
    ["unitframes.swingMain"] = { "UnitFrames.swing", "swing.bars.main.detach" },
    ["unitframes.swingOff"] = { "UnitFrames.swing", "swing.bars.off.detach" },
    ["unitframes.swingRanged"] = { "UnitFrames.swing", "swing.bars.ranged.detach" },
    ["actionbars.totembar"] = { "ActionBars.barlayout", "bars.totem.visible" },
    ["actionbars.totemtimers"] = { "ActionBars.barlayout", "totemTimers" },
    ["actionbars.bagBar"] = { "ActionBars.menus", "bagBar" }, ["actionbars.microMenu"] = { "ActionBars.menus", "microMenu" },
    ["actionbars.padTop"] = { "ActionBars.controller", "padBars.sets.top.visible" },
    ["actionbars.padLeft"] = { "ActionBars.controller", "padBars.sets.left.visible" },
    ["actionbars.padRight"] = { "ActionBars.controller", "padBars.sets.right.visible" },
    ["actionbars.padBottom"] = { "ActionBars.controller", "padBars.sets.bottom.visible" },
}

-- The options page (and a setting on it to jump to) for a mover, or nil.
function Movers.OptionsOf(key)
    local o = Movers.OPTIONS[key]
    if not o and type(key) == "string" then
        local unit = string.match(key, "^unitframes%.([%a]+)$")
        local bar = string.match(key, "^actionbars%.([%w]+)$")
        -- The player's own meter windows (infopanel.meter.<id>) go to the meters page.
        if string.match(key, "^infopanel%.meter%.") then o = Movers.OPTIONS["infopanel.meter.*"] end
        if unit then o = { "UnitFrames." .. unit, unit .. ".width" }
        elseif bar then o = { "ActionBars.barlayout", "bars." .. bar .. ".visible" } end
    end
    local Options = DUI.Options
    if not (o and Options) then return nil end
    -- A plugin's mover may name the Daylight UI page its row was meant for: the
    -- row sits in the plugin's own section.
    local scope, setting = string.match(o[3] or "", "^([^:]+):(.+)$")
    local row = scope and Options.FindRow(scope, setting)
    if row and row.page.owner then return row.page.id, o[2], o[3] end
    if Options.GetPage(o[1]) then return o[1], o[2], o[3] end
end

-- Done placing it: unlock mode ends and the options window opens at the
-- piece's settings.
function Movers.OpenOptions(key)
    local page, jump, also = Movers.OptionsOf(key)
    if not page then return end
    Movers.Lock()
    DUI.OptionsPanel.Show(page)
    -- also: the same row by "<scope>:<key>" (a plugin's row on another module's
    -- page), tried first: there a bare key could be that module's own setting.
    if also then DUI.OptionsPanel.JumpTo({ also, jump })
    elseif jump then DUI.OptionsPanel.JumpTo({ jump }) end
end

Movers.EDITOR_BUTTON = 56 -- width of each nudge button and X/Y box
Movers.EDITOR_ROW = 24 -- and their height
Movers.EDITOR_GAP = 4 -- gap between them
Movers.EDITOR_HINT = 16 -- room for the line under the title
Movers.LOCK_ICON = 10 -- the lock mark in a locked handle's corner
Movers.LOCK_TINT = 0.1 -- a locked handle's accent wash (an open one's is 0.25)

-- A handle's look for its lock: the mark eases in or out, the wash dims, and it
-- goes under the other handles (back on top when unlocked).
function Movers.PaintLock(key, instant)
    local h = handles[key]
    if not h then return end
    local on = Movers.Locked(key)
    DUI.Style.PaintAccent(h.tint, on and Movers.LOCK_TINT or 0.25)
    DUI.Widgets.EaseShown(h.lock, on, instant)
    if on then h:Lower() else h:Raise() end
end

-- Draw order for a handle's piece (Bring forward / Send back in its editor).
-- hook.can(others, up) and hook.step(others, up) get the overlapping frames.
-- can says whether a step would go: true, or false and why ("top", "bottom",
-- "range" or "layer"). step takes it and returns the same.
function Movers.SetLayerHook(key, hook)
    local e = entries[key]
    if e then e.layer = hook end
end

local function layerOthers(key)
    local others = {}
    for _, k in ipairs(Movers.Overlapping(key)) do
        local o = entries[k]
        if o and o.frame and not o.proxy then others[#others + 1] = o.frame end
    end
    return others
end

-- Whether a handle's piece can step forward (up) or back, and if not, why in words.
function Movers.CanStepLayer(key, up)
    local e = entries[key]
    if not (e and e.layer) then return false end
    local ok, why = e.layer.can(layerOthers(key), up)
    if ok then return true end
    local say = { top = L["Already over everything it overlaps"], bottom = L["Already under everything it overlaps"],
                  range = L["It can't go any further on this layer"], layer = L["That frame is on another layer. Pick this one's layer in its options."] }
    return false, say[why] or L["Nothing overlaps it"]
end

-- Moves a handle's piece one step forward (up) or back past what it overlaps.
function Movers.StepLayer(key, up)
    local e = entries[key]
    if not (e and e.layer) or InCombatLockdown() then return false end
    local ok = e.layer.step(layerOthers(key), up)
    if ok and DUI.Sound then DUI.Sound.Play("toggle") end
    return ok
end

function Movers.SetLocked(key, on)
    pieceLocks()[key] = on and true or nil
    Movers.PaintLock(key)
    if DUI.Sound then DUI.Sound.Play("toggle") end
end

-- Shown handles whose box overlaps this one's, in screen order.
function Movers.Overlapping(key)
    local h, out = handles[key], {}
    if not (h and h:IsShown()) then return out end
    local l, r, t, b = h:GetLeft(), h:GetRight(), h:GetTop(), h:GetBottom()
    if not (l and r and t and b) then return out end
    for _, k in ipairs(order) do
        local o = handles[k]
        if k ~= key and o and o:IsShown() then
            local ol, or_, ot, ob = o:GetLeft(), o:GetRight(), o:GetTop(), o:GetBottom()
            if ol and or_ and ot and ob and ol < r and or_ > l and ob < t and ot > b then out[#out + 1] = k end
        end
    end
    return out
end
-- Alt-click on stacked handles: the clicked one goes to the back and the next
-- one under the mouse comes up with its editor open, so every handle in a pile
-- can be reached by Alt-clicking again. Only Raise is used: each handle under
-- the mouse is raised in the new order, bottom first.
function Movers.CycleUnder(key)
    local h = handles[key]
    if not (h and h:IsShown()) then return nil end
    local pile, rank = {}, {}
    for i, k in ipairs(order) do
        local o = handles[k]
        rank[k] = i
        if o and o:IsShown() and (k == key or o:IsMouseOver()) then pile[#pile + 1] = k end
    end
    if #pile < 2 then return nil end
    -- Top first. The clicked handle took the click, so it's on top of a tie.
    table.sort(pile, function(a, b)
        local la, lb = handles[a]:GetFrameLevel() or 0, handles[b]:GetFrameLevel() or 0
        if la ~= lb then return la > lb end
        if a == key or b == key then return a == key end
        return rank[a] > rank[b]
    end)
    handles[key]:Raise()
    for i = #pile, 2, -1 do handles[pile[i]]:Raise() end
    local nextKey = pile[2]
    Movers.OpenEditor(nextKey)
    if DUI.Sound then DUI.Sound.Play("toggle") end
    return nextKey
end

Movers.ARROWS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }

-- One nudge of the editor's frame. An arrow key reads Shift each step, so
-- pressing it mid-hold switches to grid steps.
local function nudgeOnce(dx, dy, keyboard)
    if not editor.key then return end
    local step = keyboard and shiftDown() and Movers.GRID or 1
    Movers.Nudge(editor.key, dx * step, dy * step)
    Movers.RefreshEditor()
end

-- Holding an arrow key or a nudge button keeps nudging, faster than the
-- controller's repeat (see DUI.Repeat). The hold ends when the key or mouse
-- button comes up, even if the editor never hears it (let go over a typing
-- box), when the editor moves to another frame or closes, and when a fight
-- starts. A held button stops nudging while the cursor is off it, and starts
-- again when the cursor comes back.
Movers.HOLD_WAIT = 0.35 -- seconds held before it starts repeating
Movers.HOLD_BEAT = 0.04 -- seconds between repeats after that
-- The running hold, and the key or button it's for.
local hold, holdKey, holdButton

-- Pass keepPressed when the mouse comes up on the button: the click that
-- follows still needs pressed, so it doesn't nudge a second time.
local function stopHold(keepPressed)
    DUI.StopRepeat(hold)
    if holdButton and not keepPressed then holdButton.pressed = nil end
    hold, holdKey, holdButton = nil, nil, nil
end

-- One step at once, then the repeat. button: the nudge button held, else key is.
local function startHold(dx, dy, key, button)
    stopHold()
    local mover = editor.key
    local function held()
        if editor.key ~= mover or not editor:IsShown() or InCombatLockdown() then return false end
        if key then return type(IsKeyDown) ~= "function" or IsKeyDown(key) == true end
        return type(IsMouseButtonDown) ~= "function" or IsMouseButtonDown("LeftButton") == true
    end
    local function step()
        if button and not button:IsMouseOver() then return end
        nudgeOnce(dx, dy, key ~= nil)
    end
    hold = DUI.Repeat(step, held, Movers.HOLD_WAIT, Movers.HOLD_BEAT)
    holdKey, holdButton = key, button
end

local function nudgeButton(parent, dx, dy, text)
    local b = DUI.Widgets.Button(parent, text, Movers.EDITOR_ROW)
    b:SetWidth(Movers.EDITOR_BUTTON)
    -- A mouse press nudges at once and keeps going while held, so the click
    -- that ends it is already counted. A click with no press (the gamepad's)
    -- nudges once.
    b:HookScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not editor.key then return end
        startHold(dx, dy, nil, b)
        b.pressed = true
    end)
    b:HookScript("OnMouseUp", function()
        if hold and not holdKey then stopHold(true) end
        -- Let go off the button: no click follows to clear it.
        if not b:IsMouseOver() then b.pressed = nil end
    end)
    b:SetScript("OnClick", function()
        if b.pressed then
            b.pressed = nil
        else
            nudgeOnce(dx, dy)
        end
    end)
    return b
end

local function xyBox(parent, onEnter)
    local W = DUI.Widgets
    local box = W.Input(parent, { height = Movers.EDITOR_ROW, justify = "CENTER" })
    box:SetWidth(Movers.EDITOR_BUTTON)
    box:SetScript("OnEnterPressed", onEnter)
    return box
end

function Movers.AnchorLabels()
    return { CENTER = L["Center"], TOPLEFT = L["Top left"], TOP = L["Top"], TOPRIGHT = L["Top right"], LEFT = L["Left"],
        RIGHT = L["Right"], BOTTOMLEFT = L["Bottom left"], BOTTOM = L["Bottom"], BOTTOMRIGHT = L["Bottom right"] }
end

local function buildEditor()
    local W = DUI.Widgets
    local B, R, G = Movers.EDITOR_BUTTON, Movers.EDITOR_ROW, Movers.EDITOR_GAP
    editor = CreateFrame("Frame", "DaylightUIMoverEditor", UIParent)
    editor.BASE_H = 5 * R + 4 * G + 90 + Movers.EDITOR_HINT
    editor:SetSize(3 * B + 2 * G + 32, editor.BASE_H)
    editor:SetFrameStrata("DIALOG")
    editor:SetToplevel(true)
    editor:EnableMouse(true)
    DUI.Style.Shell(editor)
    editor.title = DUI.Style.Text(editor, DUI.Style.SIZE.head, "CENTER")
    editor.title:SetPoint("TOP", editor, "TOP", 0, -12)
    editor.hint = W.Font(editor, W.BODY, DUI.Style.SIZE.small, W.COLORS.dim)
    editor.hint:SetText(L["Arrow keys move it, Shift a grid step"])
    editor.hint:SetPoint("TOP", editor.title, "BOTTOM", 0, -3)

    -- The four nudges as a cross: Up over Down, Left and Right beside Down.
    editor.up = nudgeButton(editor, 0, 1, L["Up"])
    editor.up:SetPoint("TOP", editor, "TOP", 0, -34 - Movers.EDITOR_HINT)
    editor.down = nudgeButton(editor, 0, -1, L["Down"])
    editor.down:SetPoint("TOP", editor.up, "BOTTOM", 0, -G)
    editor.left = nudgeButton(editor, -1, 0, L["Left@@move"])
    editor.left:SetPoint("RIGHT", editor.down, "LEFT", -G, 0)
    editor.right = nudgeButton(editor, 1, 0, L["Right@@move"])
    editor.right:SetPoint("LEFT", editor.down, "RIGHT", G, 0)

    local function typed()
        local x, y = tonumber(editor.x:GetText()), tonumber(editor.y:GetText())
        if editor.key and x and y then
            Movers.SetExact(editor.key, x, y)
            Movers.RefreshEditor()
        end
        editor.x:ClearFocus()
        editor.y:ClearFocus()
    end

    -- X and Y, each a label over its box, under the left and right nudges.
    editor.x = xyBox(editor, typed)
    editor.x:SetPoint("TOP", editor.left, "BOTTOM", 0, -(G + 16))
    editor.xLabel = W.Font(editor, W.BODY, DUI.Style.SIZE.small, W.COLORS.dim)
    editor.xLabel:SetText("X")
    editor.xLabel:SetPoint("BOTTOM", editor.x, "TOP", 0, 3)
    editor.y = xyBox(editor, typed)
    editor.y:SetPoint("TOP", editor.right, "BOTTOM", 0, -(G + 16))
    editor.yLabel = W.Font(editor, W.BODY, DUI.Style.SIZE.small, W.COLORS.dim)
    editor.yLabel:SetText("Y")
    editor.yLabel:SetPoint("BOTTOM", editor.y, "TOP", 0, 3)

    editor.close = W.Button(editor, DONE or L["Done"], R)
    editor.close:SetPoint("BOTTOMLEFT", editor, "BOTTOMLEFT", 16, 12)
    editor.close:SetPoint("BOTTOMRIGHT", editor, "BOTTOMRIGHT", -16, 12)
    editor.close:SetScript("OnClick", function() DUI.Motion.Vanish(editor) end)
    -- Its settings in the options window, if it has a page.
    editor.options = W.Button(editor, OPTIONS or L["Options"], R)
    editor.options:SetPoint("BOTTOMLEFT", editor.close, "TOPLEFT", 0, G)
    editor.options:SetPoint("BOTTOMRIGHT", editor.close, "TOPRIGHT", 0, G)
    editor.options:SetScript("OnClick", function() if editor.key then Movers.OpenOptions(editor.key) end end)
    -- Which point of it stays put.
    editor.corner = W.MenuButton(editor, "", R)
    editor.corner:SetScript("OnClick", function(self)
        if not editor.key then return end
        W.OpenMenu(self, Movers.ANCHORS, Movers.AnchorLabels(), Movers.Corner(editor.key), function(at)
            Movers.SetCorner(editor.key, at)
            Movers.RefreshEditor()
        end, editor:GetWidth() - 32)
    end)
    -- Which group it moves with.
    editor.group = W.MenuButton(editor, "", R)
    editor.group:SetScript("OnClick", function(self)
        if not editor.key then return end
        local keys, values = { "none" }, { none = NONE or L["None"] }
        for _, g in ipairs(Movers.Groups()) do
            keys[#keys + 1] = g
            values[g] = string.format(L["Group %d (%d)"], g, #Movers.Members(g))
        end
        keys[#keys + 1] = "new"
        values.new = L["New group"]
        W.OpenMenu(self, keys, values, Movers.GroupOf(editor.key) or "none", function(pick)
            if pick == "none" then
                Movers.SetGroup(editor.key, nil)
            elseif pick == "new" then
                Movers.SetGroup(editor.key, Movers.NewGroup())
            else
                Movers.SetGroup(editor.key, pick)
            end
            Movers.RefreshEditor()
        end, editor:GetWidth() - 32)
    end)
    editor.group:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        DUI.Tips.Clear()
        DUI.Tips.Title(L["Move together"])
        DUI.Tips.Hint(string.format(L["Ctrl-click: %s"], L["another frame adds it to this group, or takes it out"]))
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    editor.group:HookScript("OnLeave", W.HideTooltip)
    -- Lock in place: a label and a switch on one row.
    editor.lock = CreateFrame("Frame", nil, editor)
    editor.lock:SetHeight(R)
    editor.lock.label = DUI.Style.Text(editor.lock, DUI.Style.SIZE.body, "LEFT")
    editor.lock.label:SetPoint("LEFT", editor.lock, "LEFT", 2, 0)
    editor.lock.label:SetText(L["Lock in place"])
    DUI.Style.InkText(editor.lock.label, "TEXT")
    editor.lock.switch = W.Switch(editor.lock)
    editor.lock.switch:SetPoint("RIGHT", editor.lock, "RIGHT", 0, 0)
    editor.lock.switch:SetScript("OnClick", function()
        if not editor.key then return end
        Movers.SetLocked(editor.key, not Movers.Locked(editor.key))
        Movers.RefreshEditor()
    end)
    editor.lock.switch:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        DUI.Tips.Clear()
        DUI.Tips.Title(L["Lock in place"])
        DUI.Tips.Text(L["It can't be dragged, nudged or reset by accident, and its handle goes under the others."])
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    editor.lock.switch:HookScript("OnLeave", W.HideTooltip)
    -- Draw order: Bring forward and Send back, a row each.
    editor.forward = W.Button(editor, L["Bring forward"], R)
    editor.back = W.Button(editor, L["Send back"], R)
    editor.layerReset = W.Button(editor, L["Reset layer"], R)
    editor.layerReset:SetScript("OnClick", function()
        local e = editor.key and entries[editor.key]
        if e and e.layer and e.layer.reset and not InCombatLockdown() then
            e.layer.reset()
            if DUI.Sound then DUI.Sound.Play("toggle") end
        end
    end)
    -- Grayed out when the step can't go, with the reason in its tooltip.
    local steps = { { editor.forward, true, L["Bring forward"], L["Draws it over the next frame it overlaps."] },
                    { editor.back, false, L["Send back"], L["Draws it under the next frame it overlaps."] } }
    for _, s in ipairs(steps) do
        local b, up, title, desc = s[1], s[2], s[3], s[4]
        b:SetScript("OnClick", function()
            if editor.key then Movers.StepLayer(editor.key, up) end
        end)
        -- Its tooltip shows while it's grayed out too.
        b:SetMotionScriptsWhileDisabled(true)
        b:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            DUI.Tips.Clear()
            DUI.Tips.Title(title)
            DUI.Tips.Text(b.why or desc)
            DUI.Tips.Flush(GameTooltip)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", W.HideTooltip)
    end
    -- Handles hidden under this one: pick one to bring it up and edit it.
    editor.under = W.MenuButton(editor, "", R)
    editor.under:SetScript("OnClick", function(self)
        if not editor.key then return end
        local keys, values = Movers.Overlapping(editor.key), {}
        for _, k in ipairs(keys) do values[k] = L[entries[k].label] end
        W.OpenMenu(self, keys, values, nil, function(k)
            if handles[k] then handles[k]:Raise() end
            Movers.OpenEditor(k)
        end, editor:GetWidth() - 32)
    end)
    editor.under:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        DUI.Tips.Clear()
        DUI.Tips.Title(L["Frames under this"])
        DUI.Tips.Hint(string.format(L["Alt-click: %s"], L["a frame sends it to the back, so the one under it comes up"]))
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    editor.under:HookScript("OnLeave", W.HideTooltip)
    -- Arrow keys nudge it while this is open (Shift moves a grid step), and keep
    -- nudging while held. Every other key passes through to the game, and a box
    -- being typed in keeps them.
    editor:EnableKeyboard(true)
    editor:SetPropagateKeyboardInput(true)
    editor:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        local arrow = editor.key and Movers.ARROWS[key]
        self:SetPropagateKeyboardInput(not arrow)
        if arrow then
            startHold(arrow[1], arrow[2], key)
        end
    end)
    editor:SetScript("OnKeyUp", function(_, key)
        if hold and holdKey == key then stopHold() end
    end)
    editor:HookScript("OnHide", function() stopHold() end)
    editor:Hide()
    DUI.Motion.Window(editor, 6)
end

-- An offset as the X/Y boxes show it: one decimal, dropped when whole. Spots
-- are saved on screen pixels, which are fractions of a unit, so whole numbers
-- alone would show two spots a pixel or two apart as the same number.
function Movers.ShowOffset(v)
    local s = string.format("%.1f", v)
    s = string.gsub(s, "%.0$", "")
    if s == "-0" then s = "0" end
    return s
end

-- The X/Y boxes follow the piece while it's dragged, dropped or reset, by itself or
-- with its group. A box being typed in is left alone.
function Movers.ShowSpot()
    if not editor or not DUI.Motion.Shown(editor) or not editor.key then return end
    local x, y = Movers.Position(editor.key)
    if not x then return end
    for box, v in pairs({ [editor.x] = x, [editor.y] = y }) do
        local s = Movers.ShowOffset(v)
        if not box:HasFocus() and box:GetText() ~= s then box:SetText(s) end
    end
end

-- Re-reads the mover's position into the X/Y boxes (after a nudge, or when the
-- editor opens).
function Movers.RefreshEditor()
    if not editor or not DUI.Motion.Shown(editor) or not editor.key then return end
    editor.corner.SetLabel(string.format(L["Anchor: %s"], Movers.AnchorLabels()[Movers.Corner(editor.key)]))
    local g = Movers.GroupOf(editor.key)
    editor.group.SetLabel(g and string.format(L["Group %d (%d)"], g, #Movers.Members(g)) or L["No group"])
    local locked = Movers.Locked(editor.key)
    editor.lock.switch.SetOn(locked)
    for _, b in ipairs({ editor.up, editor.down, editor.left, editor.right }) do b.SetOff(locked) end
    if entries[editor.key] and entries[editor.key].layer then
        for _, s in ipairs({ { editor.forward, true }, { editor.back, false } }) do
            local ok, why = Movers.CanStepLayer(editor.key, s[2])
            s[1].why = why
            s[1].SetOff(not ok)
        end
    end
    local x, y = Movers.Position(editor.key)
    if not x then return end
    editor.x:SetText(Movers.ShowOffset(x))
    editor.y:SetText(Movers.ShowOffset(y))
end

function Movers.CloseEditor()
    stopHold()
    if editor then DUI.Motion.Vanish(editor) end
end

function Movers.OpenEditor(key)
    local e = entries[key]
    if not e then return end
    if not editor then buildEditor() end
    editor.key = key
    local hasOptions, corner = Movers.OptionsOf(key) ~= nil, Movers.Cornerable(key)
    editor.options:SetShown(hasOptions)
    editor.corner:SetShown(corner)
    local layered = e.layer ~= nil
    editor.forward:SetShown(layered)
    editor.back:SetShown(layered)
    editor.layerReset:SetShown(layered)
    local below = #Movers.Overlapping(key)
    editor.under:SetShown(below > 0)
    if below > 0 then editor.under.SetLabel(string.format(L["Frames under this (%d)"], below)) end
    -- From the bottom up: Done, Options, Anchor, Group, Lock, Under, however many there are.
    local G, under, rows = Movers.EDITOR_GAP, hasOptions and editor.options or editor.close, 0
    for _, b in ipairs({ corner and editor.corner or false, editor.group, editor.lock, layered and editor.layerReset or false, layered and editor.back or false,
                         layered and editor.forward or false,
                         below > 0 and editor.under or false }) do
        if b then
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", under, "TOPLEFT", 0, G)
            b:SetPoint("BOTTOMRIGHT", under, "TOPRIGHT", 0, G)
            under, rows = b, rows + 1
        end
    end
    if not hasOptions then rows = rows - 1 end
    editor:SetHeight(editor.BASE_H + rows * (Movers.EDITOR_ROW + G))
    editor.title:SetText(L[e.label])
    DUI.Style.InkText(editor.title, "pop") -- the accent, read when it opens
    editor:ClearAllPoints()
    local h = handles[key]
    if h then
        -- Below the frame, unless there's no room under it, then above.
        local bottom, eh = h:GetBottom(), editor:GetHeight()
        if type(bottom) == "number" and type(eh) == "number"
            and bottom * h:GetEffectiveScale() < (eh + 8) * editor:GetEffectiveScale() then
            editor:SetPoint("BOTTOM", h, "TOP", 0, 8)
        else
            editor:SetPoint("TOP", h, "BOTTOM", 0, -8)
        end
    else
        editor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    editor:Show()
    Movers.RefreshEditor()
end

function Movers.Editor() return editor end

-- A "Lock" button at the top middle of the screen for as long as unlock mode
-- is on, however it was started (options window, /dui unlock, the panel
-- button). It ends unlock mode, and the options window (if unlocking hid it)
-- listens for that and reopens itself.
local lockButton

-- "Snap to grid" and "Snap to frames" (the magnet, Movers.Magnet): the same
-- settings as on the Layout page, lit while on. Unlock mode's bar and the
-- cooldown layout editor's pill each make a pair, and Sync() re-reads the
-- setting since the other pair may have flipped it.
function Movers.SnapButtons(parent, height, width)
    local W = DUI.Widgets
    local snap = W.Button(parent, L["Snap to grid"], height)
    snap.FitWidth(width)
    function snap.Sync() snap.SetActive(DUI.DB.General().gridSnap and true or false) end
    snap:SetScript("OnClick", function()
        DUI:Set("general", "gridSnap", not DUI.DB.General().gridSnap)
        snap.Sync()
        showGrid(gridWanted())
    end)
    local mag = W.Button(parent, L["Snap to frames"], height)
    mag.FitWidth(width)
    function mag.Sync() mag.SetActive(DUI.DB.General().magnet ~= false) end
    mag:SetScript("OnClick", function()
        DUI:Set("general", "magnet", DUI.DB.General().magnet == false)
        mag.Sync()
    end)
    snap.Sync()
    mag.Sync()
    return snap, mag
end

-- A dark pill behind unlock mode's buttons. They have no fill of their own
-- (they're made for our windows), so over the bare world they were see-through
-- and a handle under them showed through.
local PILL_PAD = 8
local function pill()
    local p = CreateFrame("Frame", nil, UIParent)
    -- Above the movers (DIALOG) so a mover parked at the top middle of the screen
    -- can't cover it.
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetFrameLevel(100)
    p:EnableMouse(true)
    DUI.Style.Shell(p, {})
    return p
end

-- The Lock bar can be dragged by its edges, and the area box by its
-- background. The box and the Finish setup button hang under the bar, so
-- dragging either moves them all. The spot is kept account-wide as an offset
-- from the top middle of the screen, so a UI scale change can't lose it.
local function barSpot()
    local spot = DUI.DB.Root().unlockBarSpot
    if type(spot) == "table" and type(spot[1]) == "number" and type(spot[2]) == "number" then
        return spot[1], spot[2]
    end
    return 0, -16
end

local function placeBar(bar, y)
    local x, home = barSpot()
    bar:ClearAllPoints()
    bar:SetPoint("TOP", UIParent, "TOP", x, y or home)
end

-- Folding slides the bar (and what hangs under it) up into the tab at the top
-- of the screen as it fades, and opening slides it back down to its spot.
local TAB_Y = -4
local slideKey = {}
local function slideBar(bar, open)
    local _, home = barSpot()
    local from = bar.slideY or (open and TAB_Y or home)
    local M = DUI.Motion
    M.Tween(slideKey, from, open and home or TAB_Y, M.NORMAL, function(y)
        bar.slideY = y
        placeBar(bar, y)
    end, function()
        bar.slideY = nil
        placeBar(bar)
    end)
end

function Movers.DragBar(handle)
    local function stop()
        local bar = lockButton and lockButton.bar
        if not (bar and bar.dragging) then return end
        bar.dragging = nil
        bar:StopMovingOrSizing()
        bar:SetUserPlaced(false)
        local l, t, w = bar:GetLeft(), bar:GetTop(), bar:GetWidth()
        if type(l) == "number" and type(t) == "number" and type(w) == "number" then
            DUI.DB.Root().unlockBarSpot = { l + w / 2 - UIParent:GetWidth() / 2, t - UIParent:GetHeight() }
        end
        placeBar(bar)
    end
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        local bar = lockButton and lockButton.bar
        if not (bar and Movers.unlocked) or bar.slideY then return end
        bar.dragging = true
        bar:StartMoving()
    end)
    handle:SetScript("OnDragStop", stop)
    handle:HookScript("OnHide", stop)
end

-- Buttons a module adds to the bar, between Areas and Hide: the cooldown
-- layout editor has no handle of its own, so this is where a player moving
-- frames finds it. Each shows only while its shown() says so, and a click
-- locks first, since the editor and unlock mode both own the screen.
local barExtras = {}
function Movers.AddBarButton(label, onClick, shown, tip)
    barExtras[#barExtras + 1] = { label = label, onClick = onClick, shown = shown, tip = tip }
end

function Movers.BarButtons()
    local list = {}
    for _, e in ipairs(barExtras) do list[#list + 1] = e.button end
    return list
end

local function extraButton(bar, e)
    local W = DUI.Widgets
    local b = W.Button(bar, e.label, 30)
    b.FitWidth(90)
    b:SetFrameLevel(bar:GetFrameLevel() + 2)
    b:SetScript("OnClick", function()
        Movers.Lock()
        DUI.SafeCall(e.onClick)
    end)
    if e.tip then
        b:HookScript("OnEnter", function(self) W.Tooltip(self, e.label, e.tip) end)
        b:HookScript("OnLeave", W.HideTooltip)
    end
    return b
end

-- Lines the bar's buttons up left to right, the added ones only while wanted,
-- and sizes the pill round them.
local function layBar()
    local bar = lockButton.bar
    local prev = lockButton.areas
    local width = PILL_PAD + lockButton:GetWidth() + 8 + lockButton.snap:GetWidth()
        + 8 + lockButton.magnet:GetWidth() + 8 + lockButton.areas:GetWidth()
    for _, e in ipairs(barExtras) do
        local want = not Movers.barHidden and e.shown() and true or false
        if want and not e.button then e.button = extraButton(bar, e) end
        if e.button then
            e.button:SetShown(want)
            if want then
                e.button:ClearAllPoints()
                e.button:SetPoint("LEFT", prev, "RIGHT", 8, 0)
                prev = e.button
                width = width + 8 + e.button:GetWidth()
            end
        end
    end
    lockButton.fold:ClearAllPoints()
    lockButton.fold:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    bar:SetWidth(width + 8 + lockButton.fold:GetWidth() + PILL_PAD)
end

local function showLockButton(show)
    if show and not lockButton then
        local bar = pill()
        bar:SetMovable(true)
        bar:SetClampedToScreen(true)
        placeBar(bar)
        bar:SetHeight(30 + 2 * PILL_PAD)
        lockButton = DUI.Widgets.Button(bar, L["Lock"], 30)
        lockButton:SetFrameLevel(bar:GetFrameLevel() + 2)
        lockButton:SetPoint("LEFT", bar, "LEFT", PILL_PAD, 0)
        lockButton.FitWidth(120)
        lockButton:SetScript("OnClick", Movers.Lock)
        lockButton.bar = bar

        -- "Snap to grid" and "Snap to frames" beside it.
        local snap, mag = Movers.SnapButtons(bar, 30, 120)
        snap:SetFrameLevel(bar:GetFrameLevel() + 2)
        snap:SetPoint("LEFT", lockButton, "RIGHT", 8, 0)
        mag:SetFrameLevel(bar:GetFrameLevel() + 2)
        mag:SetPoint("LEFT", snap, "RIGHT", 8, 0)
        lockButton.snap, lockButton.magnet = snap, mag

        -- Opens or closes the box of area checkboxes, lit while it's open.
        local areas = DUI.Widgets.Button(bar, L["Areas"], 30)
        areas.FitWidth(90)
        areas:SetFrameLevel(bar:GetFrameLevel() + 2)
        areas:SetPoint("LEFT", mag, "RIGHT", 8, 0)
        function areas.Sync() areas.SetActive(DUI.TestBox.Unlock.IsOpen()) end
        areas:SetScript("OnClick", function()
            DUI.TestBox.Unlock.SetOpen(not DUI.TestBox.Unlock.IsOpen())
        end)
        DUI.On("UnlockBoxChanged", areas.Sync)
        lockButton.areas = areas

        -- Folds the bar (and the boxes under it) up into a small tab, for handles
        -- that sit beneath it.
        local fold = DUI.Widgets.Button(bar, L["Hide"], 30)
        fold.FitWidth(80)
        fold:SetFrameLevel(bar:GetFrameLevel() + 2)
        fold:SetScript("OnClick", function() Movers.SetBarHidden(true) end)
        lockButton.fold = fold

        -- The tab that brings it back, small and at the very top.
        local tab = pill()
        tab:SetPoint("TOP", UIParent, "TOP", 0, TAB_Y)
        tab:SetHeight(22 + 2 * PILL_PAD)
        local unfold = DUI.Widgets.Button(tab, L["Show"], 22)
        unfold:SetFrameLevel(tab:GetFrameLevel() + 2)
        unfold:SetPoint("CENTER", tab, "CENTER", 0, 0)
        unfold.FitWidth(70)
        unfold:SetScript("OnClick", function() Movers.SetBarHidden(false) end)
        tab:SetWidth(unfold:GetWidth() + 2 * PILL_PAD)
        tab:Hide()
        lockButton.tab, lockButton.unfold = tab, unfold

        -- The setup guide was never finished, so moves are lost at logout. Shown lit
        -- under the bar, with the reason on hover. A click opens the guide.
        local under = pill()
        under:SetPoint("TOP", bar, "BOTTOM", 0, -6)
        under:SetHeight(26 + 2 * PILL_PAD)
        local setup = DUI.Widgets.Button(under, L["Finish setup to keep your moves"], 26)
        setup:SetFrameLevel(under:GetFrameLevel() + 2)
        setup:SetPoint("CENTER", under, "CENTER", 0, 0)
        setup.FitWidth(120)
        under:SetWidth(setup:GetWidth() + 2 * PILL_PAD)
        setup.bar = under
        under:Hide() -- showLockButton eases it in when there is something to finish
        setup.SetActive(true)
        setup:HookScript("OnEnter", function(self) DUI.Installer.UnsavedTip(self) end)
        setup:HookScript("OnLeave", DUI.Widgets.HideTooltip)
        setup:SetScript("OnClick", function() DUI.Installer.OpenToSave() end)
        lockButton.setup = setup
        Movers.DragBar(bar)
        Movers.DragBar(under)
    end
    if lockButton then
        local parts = { lockButton.bar, lockButton.tab, lockButton.setup.bar }
        local children = { lockButton, lockButton.snap, lockButton.magnet, lockButton.areas,
                           lockButton.fold, lockButton.unfold, lockButton.setup }
        if not show then
            -- Locking puts everything away at once.
            for _, p in ipairs(parts) do p:Hide(); p:SetAlpha(1) end
            for _, c in ipairs(children) do c:Hide() end
            for _, e in ipairs(barExtras) do if e.button then e.button:Hide() end end
            DUI.Motion.Tween(slideKey, 0, 0, 0)
            lockButton.bar.slideY, lockButton.folded = nil, nil
            placeBar(lockButton.bar)
            return
        end
        -- Folded, only the small tab shows. Each pill eases in or out, and its
        -- buttons go with it (they're its children).
        local bar = not Movers.barHidden
        local setup = bar and DUI.DB.Unsaved() and true or false
        for _, child in ipairs(children) do child:SetShown(child ~= lockButton.setup or setup) end
        layBar()
        local M = DUI.Motion
        -- Slides only when it folds or opens, not when unlock mode starts.
        local folded = not bar
        local slides = lockButton.folded ~= nil and lockButton.folded ~= folded
        lockButton.folded = folded
        if slides then slideBar(lockButton.bar, bar) end
        M.AlphaTo(lockButton.bar, bar and 1 or 0, slides and M.NORMAL or M.FAST, not bar)
        M.AlphaTo(lockButton.tab, bar and 0 or 1, M.FAST, bar)
        M.AlphaTo(lockButton.setup.bar, setup and 1 or 0, M.FAST, not setup)
        if bar then
            lockButton.snap.Sync()
            lockButton.magnet.Sync()
            lockButton.areas.Sync()
        end
    end
end

-- Folds the Lock bar into its small tab, or opens it again. Kept until the
-- game closes, so a bar you put away stays away through lock and unlock.
function Movers.SetBarHidden(hide)
    hide = hide and true or false
    if (Movers.barHidden or false) == hide then return end
    Movers.barHidden = hide
    if Movers.unlocked then showLockButton(true) end
    DUI.Fire("UnlockBarChanged", hide)
end

function Movers.LockButton() return lockButton end
function Movers.SnapButton() return lockButton and lockButton.snap end
function Movers.MagnetButton() return lockButton and lockButton.magnet end
function Movers.SetupButton() return lockButton and lockButton.setup end

-- The first move made the profile a real one, so the finish-setup button has
-- nothing left to warn about and fades away.
DUI.On("ProfileKept", function()
    local setup = lockButton and lockButton.setup
    if setup and setup.bar:IsShown() then DUI.Motion.AlphaTo(setup.bar, 0, DUI.Motion.FAST, true) end
    local P = DUI.OptionsPanel
    local nav = P and P.Nav and P.Nav()
    if nav and nav.SyncSetup then nav.SyncSetup() end
end)

-- Areas whose handles the unlock box can tuck away, so the ones under them
-- can be reached. A handle belongs to the first area its key matches.
Movers.AREAS = {
    { id = "cast",       label = "Cast Bars",     match = "^unitframes%.%a*[Cc]astbar" },
    { id = "group",      label = "Group Frames",  match = "^unitframes%.raid" },
    { id = "group",      match = "^unitframes%.party" },
    { id = "group",      match = "^unitframes%.arena" },
    { id = "group",      match = "^unitframes%.boss" },
    { id = "unit",       label = "Unit Frames",   match = "^unitframes%." },
    { id = "actionbars", label = "Action Bars",   match = "^actionbars%." },
    { id = "buffs",      label = "Buffs",         match = "^buffs%." },
    { id = "infopanel",  label = "Info Panel",    match = "^infopanel" },
    { id = "quests",     label = "Quests",        match = "^quests%." },
    { id = "chat",       label = "Chat",          match = "^chat" },
    { id = "bags",       label = "Bags",          match = "^bags%." },
    { id = "tooltip",    label = "Tooltip",       match = "^tooltip" },
    { id = "combattext", label = "Combat Text",   match = "^combattext%." },
    { id = "procs",      label = "Proc alerts",   match = "^procs%." },
    { id = "boss",       label = "Boss timeline", match = "^boss%." },
    { id = "game",       label = "Game Frames",   match = "^game%." },
    -- The QoL banners and timers all sit near the top middle, on top of one
    -- another, so each gets its own box under its own name. They used to be
    -- under Other, so a piece never ticked by itself follows Other's box.
    { id = "qol",        match = "^qol%.", each = true, from = "other" },
    { id = "other",      label = "Other",         match = "" },
}

local function areaFor(key)
    for _, a in ipairs(Movers.AREAS) do
        if string.find(key, a.match) then return a end
    end
end

-- An area with `each` gives every handle its own box, named by its key.
function Movers.AreaOf(key)
    local a = areaFor(key)
    if not a then return "other" end
    return a.each and key or a.id
end

-- Account-wide, like the test box's choices.
local function hiddenAreas()
    local root = DUI.DB.Root()
    if type(root.unlockHidden) ~= "table" then root.unlockHidden = {} end
    return root.unlockHidden
end

function Movers.AreaShown(id)
    local hidden = hiddenAreas()
    local v = hidden[id]
    if v == nil then
        local a = entries[id] and areaFor(id)
        if a and a.each and a.from then v = hidden[a.from] end
    end
    return v ~= true
end

-- A frame in use whose handle would show while unlocked, whatever the box says.
function Movers.InUse(key)
    local e = entries[key]
    return e ~= nil and not (e.suspended and not e.detach) and not (e.active and not e.active())
end

-- The areas with at least one handle in use, in AREAS order.
function Movers.Areas()
    local used, out, seen = {}, {}, {}
    for _, key in ipairs(order) do
        if Movers.InUse(key) then used[Movers.AreaOf(key)] = true end
    end
    for _, a in ipairs(Movers.AREAS) do
        if a.each then
            local own = {}
            for _, key in ipairs(order) do
                if used[key] and areaFor(key) == a then own[#own + 1] = { key = key, label = entries[key].label } end
            end
            table.sort(own, function(x, y) return L[x.label] < L[y.label] end)
            for _, row in ipairs(own) do out[#out + 1] = row end
        elseif a.label and used[a.id] and not seen[a.id] then
            seen[a.id] = true
            out[#out + 1] = { key = a.id, label = a.label }
        end
    end
    return out
end

-- While unlocked, a frame's handle shows if it's in use and its area isn't
-- tucked away, else it's hidden. active is an optional check that the frame is
-- in use at all (a bar set to Hidden, a bag bar turned off), rechecked when its
-- setting changes.
function Movers.Recheck(key)
    local e = entries[key]
    if not (e and Movers.unlocked) then return end
    if not Movers.InUse(key) or not Movers.AreaShown(Movers.AreaOf(key)) then
        if handles[key] then handles[key]:Hide() end
        return
    end
    handles[key] = handles[key] or makeHandle(e)
    Movers.PlaceHandle(e, handles[key], true)
    Movers.PaintLock(key, true)
    handles[key]:Show()
    Movers.PaintGroups()
end

-- The unlock box's tick: the area's handles fade out (then hide) or back in.
function Movers.SetAreaShown(id, on)
    on = on and true or false
    if Movers.AreaShown(id) == on then return end
    -- A box that follows another keeps an explicit "shown", or it would fall
    -- back to the other box again.
    local a = entries[id] and areaFor(id)
    if a and a.each and a.from then hiddenAreas()[id] = not on
    else hiddenAreas()[id] = (not on) or nil end
    if Movers.unlocked then
        local list = {}
        for _, key in ipairs(order) do
            if Movers.AreaOf(key) == id then
                local h = handles[key]
                if on then
                    Movers.Recheck(key)
                    h = handles[key]
                    if h and h:IsShown() then h:SetAlpha(0); list[#list + 1] = h end
                elseif h and h:IsShown() then
                    list[#list + 1] = h
                end
            end
        end
        if not on and editor and editor.key and Movers.AreaOf(editor.key) == id then Movers.CloseEditor() end
        DUI.Motion.Tween("movers:area:" .. id, on and 0 or 1, on and 1 or 0, DUI.Motion.FAST, function(p)
            for _, h in ipairs(list) do h:SetAlpha(p) end
        end, function()
            if Movers.AreaShown(id) then return end
            for _, h in ipairs(list) do h:Hide(); h:SetAlpha(1) end
        end)
    end
    DUI.Fire("UnlockAreaChanged", id, on)
end

-- While unlocked, the screen outside a narrower play area is shaded, so the
-- player sees where pieces may go. A thin line marks each of the area's edges.
Movers.SHADE_ALPHA = 0.45
local shade

local function layoutShade()
    local inset, h = Movers.Inset(), UIParent:GetHeight()
    local line = DUI.Pixel.Unit(shade)
    for _, side in ipairs({ shade.l, shade.r }) do side:SetSize(inset, h) end
    for _, edge in ipairs({ shade.le, shade.re }) do edge:SetSize(line, h) end
    shade.le:SetPoint("TOPLEFT", shade, "TOPLEFT", inset, 0)
    shade.re:SetPoint("TOPRIGHT", shade, "TOPRIGHT", -inset, 0)
end

local function showShade(on)
    if not on or Movers.Inset() < 0.5 then
        if shade then shade:Hide() end
        return
    end
    if not shade then
        shade = CreateFrame("Frame", nil, UIParent)
        shade:SetAllPoints(UIParent)
        shade:SetFrameStrata("BACKGROUND")
        shade:EnableMouse(false)
        shade.l = shade:CreateTexture(nil, "BACKGROUND")
        shade.l:SetPoint("TOPLEFT", shade, "TOPLEFT", 0, 0)
        shade.r = shade:CreateTexture(nil, "BACKGROUND")
        shade.r:SetPoint("TOPRIGHT", shade, "TOPRIGHT", 0, 0)
        shade.le = shade:CreateTexture(nil, "BORDER")
        shade.re = shade:CreateTexture(nil, "BORDER")
    end
    local c, b = DUI.Style.BACKGROUND, DUI.Style.BAND
    for _, side in ipairs({ shade.l, shade.r }) do DUI.Palette.Paint(side, "SetColorTexture", c, Movers.SHADE_ALPHA) end
    for _, edge in ipairs({ shade.le, shade.re }) do DUI.Palette.Paint(edge, "SetColorTexture", b, 0.9) end
    layoutShade()
    shade:Show()
end

function Movers.Shade() return shade end

-- Unlock mode's handles and grid fade in together (one tween for all) and out
-- the same way on Lock. A fight locks them at once.
local unlockP = 1
local function paintUnlock(p)
    unlockP = p
    for _, h in pairs(handles) do if h:IsShown() then h:SetAlpha(p) end end
    if grid and grid:IsShown() then grid:SetAlpha(p) end
    if shade and shade:IsShown() then shade:SetAlpha(p) end
end

local function unlockDone()
    if Movers.unlocked then return end
    paintUnlock(1) -- back to full for next time, then hidden
    for _, h in pairs(handles) do h:Hide() end
    showGrid(gridWanted())
    showShade(false)
end

function Movers.Unlock()
    if InCombatLockdown() then
        DUI.Print(L["Can't unlock frames during combat."])
        return false
    end
    Movers.unlocked = true
    for _, key in ipairs(order) do Movers.Recheck(key) end
    showGrid(gridWanted())
    showShade(true)
    local from = unlockP < 1 and unlockP or 0
    DUI.Motion.Tween("movers:unlock", from, 1, DUI.Motion.FAST, paintUnlock)
    showLockButton(true)
    DUI.Fire("UnlockChanged", true)
    DUI.Print(L["Unlocked. Drag to move, scroll to resize, right-click to put back, /dui lock when done."])
    if DUI.DB.Unsaved() then
        DUI.Print(L["This character hasn't finished the setup guide, so moved frames go back when you log out. Type /dui install to finish it."])
    end
    return true
end

function Movers.Lock()
    if not Movers.unlocked then return end
    Movers.unlocked = false
    if InCombatLockdown() then
        DUI.Motion.Tween("movers:unlock", 0, 0, 0)
        unlockDone()
    else
        DUI.Motion.Tween("movers:unlock", unlockP, 0, DUI.Motion.FAST, paintUnlock, unlockDone)
    end
    showLockButton(false)
    Movers.CloseEditor()
    DUI.Fire("UnlockChanged", false)
end

DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if not Movers.unlocked then return end
    for _, key in ipairs(order) do entries[key].frame:StopMovingOrSizing() end
    -- A drag cut short by combat ends as if dropped where it is (no snap glide):
    -- saved, with its follow OnUpdate turned off.
    for _, h in pairs(handles) do
        if h.moving then
            h.others = nil
            h:GetScript("OnDragStop")(h)
        end
    end
    Movers.Lock()
    DUI.Print(L["Frames locked for combat."])
end)

DUI.On("StyleChanged", function()
    Movers.ApplyAll()
    if grid then
        gridDirty = true
        showGrid(gridWanted())
        if Movers.unlocked and lockButton then lockButton.snap.Sync() end
    end
    -- A new screen size or UI scale moves the play area's edges too.
    if Movers.unlocked then showShade(true) end
end)

-- Picks the play area ("full", "21:9" or "16:9"). Pieces are placed again
-- after a fight. Picking a narrower one asks once whether to bring in the
-- pieces placed outside it; picking a wider one asks nothing.
local areaFrom
function Movers.SetPlayArea(v)
    if not Movers.PLAY_SHAPES[v] then v = nil end
    local root = DUI.DB.Root()
    if root.playArea == v then return end
    areaFrom = areaFrom or Movers.Width()
    root.playArea = v
    DUI.AfterCombat(function()
        local from = areaFrom
        areaFrom = nil
        Movers.ApplyAll()
        gridDirty = true
        if grid then showGrid(gridWanted()) end
        if Movers.unlocked then showShade(true) end
        DUI.Fire("PlayAreaChanged", Movers.PlayAreaShape())
        local P = DUI.Profiles
        if not (from and Movers.Width() < from - 0.5 and P and P.BringIn and P.BringIn(from, true)) then return end
        DUI.Widgets.Ask({ key = "playarea",
            text = L["Some of your frames sit outside the new play area. Bring them in? Each keeps its distance from its own edge."],
            yes = L["Bring them in"], no = L["Leave them"],
            onYes = function()
                DUI.AfterCombat(function() P.BringIn(from) end, "playarea:bringin")
            end })
    end, "playarea")
end

DUI.RegisterCommand("unlock", Movers.Unlock, function() return L["/dui unlock - move frames"] end)
DUI.RegisterCommand("lock", Movers.Lock, function() return L["/dui lock - finish moving"] end)
DUI.RegisterCommand("reset", function()
    Movers.ResetAll()
    DUI.Print(L["All frames are back in their default places."])
end, function() return L["/dui reset - put every frame back"] end)
