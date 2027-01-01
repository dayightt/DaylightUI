-- Daylight UI's own controller bars. The game's buttons keep the keys, the slots
-- and every press; they are made see-through, and a plain picture of each one is
-- drawn where the layout puts it. A picture takes no click, so it can move, grow
-- and light up in a fight, which a real action button never can. Mouse clicks and
-- drags are PadClicks.lua's.

local _, ns = ...
local DUI = DaylightUI
local Style, Motion, Pad = DUI.Style, DUI.Motion, DUI.Pad

local PadBars = {}
ns.PadBars = PadBars

-- The four sets of eight, by the triggers that bring each up, and the game's bar
-- that holds its buttons.
PadBars.SETS = { "top", "left", "right", "bottom" }
PadBars.BARS = { top = "topBar", left = "leftBar", right = "rightBar", bottom = "bottomBar" }
-- Where the game hangs each set. Another bar can take a set's place there (the
-- targeting bars while a shoulder button is held, the shortcuts bar, a stance or
-- possess bar): the game hides the set and shows that bar instead.
PadBars.ANCHORS = { top = "TopCenteredAnchor", left = "LeftCenteredAnchor", right = "RightCenteredAnchor",
                    bottom = "BottomCenteredAnchor" }
PadBars.DIM = 0.3           -- a button the game has switched off (nothing to assist, no pet)
-- The game's own layout, number for number: the group's size, each set's middle
-- from the group's middle, and each button from its set's middle, small (REST)
-- and grown (HELD). Buttons run left, up, right, down: the D-pad, then the face.
PadBars.BOX = { 656, 202 }
PadBars.SPOTS = { top = { 0, 58 }, left = { -195, 0 }, right = { 195, 0 }, bottom = { 0, -58 } }
PadBars.REST = { square = 32, round = 30,
                 { -92, 0 }, { -58, 17 }, { -24, 0 }, { -58, -17 }, { 25, 0 }, { 55, 18 }, { 85, 0 }, { 55, -18 } }
PadBars.HELD = { square = 40, round = 38,
                 { -119, 0 }, { -75, 23 }, { -31, 0 }, { -75, -23 }, { 32, 0 }, { 70, 23 }, { 108, 0 }, { 70, -23 } }
PadBars.HOME = 70           -- the group's bottom edge from the screen's, with no game bars to go by
-- Bars height and Bars sideways (padBars.groupY, groupX): the whole group shifted
-- from where the game puts its bars, px. Sets never moved by hand, the game's
-- class buttons and their hints, and the box other frames start above go with it.
PadBars.SHIFT_RANGE = { x = { -500, 500 }, y = { -150, 300 } }
-- The Tight layout (padBars.tight): the left trigger's set, the top set and
-- the right trigger's set side by side in one row, both triggers' set under the
-- top one, the group's bottom edge where the game's is. Each set is as far from
-- its neighbors as their own settings make them with one of the two held (only
-- one set is ever held), plus this gap, so a set that grows never reaches the next.
PadBars.TIGHT_GAP = 6
-- The game's round class buttons (paladin, druid and warrior spells, hunter and
-- warlock pets) go beside both triggers' set in the Tight layout, as far from it
-- as the gap, with their LB+LT and RB+RT hints this far under them
-- (MainActionBarFrame.xml). Their size when the game's can't be measured.
PadBars.CLASS = { size = 40, drop = 30 }
PadBars.CLASS_BUTTONS = { left = "LeftClassAction", right = "RightClassAction" }
PadBars.CLASS_HINTS = { left = "LeftInputPrompt", right = "RightInputPrompt" }
-- Each set is placed on its own in unlock mode. Its handle is the size of the
-- game's small set.
PadBars.SET_BOX = { 208, 68 }
PadBars.MOVERS = { top = "actionbars.padTop", left = "actionbars.padLeft", right = "actionbars.padRight",
                   bottom = "actionbars.padBottom" }
PadBars.LABELS = { top = "Controller bar", left = "Controller bar (left trigger)", right = "Controller bar (right trigger)",
                   bottom = "Controller bar (both triggers)" }
PadBars.ROUND_FROM = 5      -- buttons from this index on are a set's face buttons
PadBars.POLL = 0.03         -- seconds between two looks at the controller
PadBars.SPECIALS = 0.2      -- seconds between two looks at the game's own pictures
PadBars.STEP = 0            -- every button of a set springs open together
PadBars.BACK = 2.6          -- how far a button springs past its size before it settles
PadBars.RIPPLE = { from = 10, to = 180, alpha = 0.12 }
PadBars.FLASH = { grow = 1.35, alpha = 0.3 }
-- The button prompt's middle from the button's corner, given for the bottom
-- right one; the other corners mirror it.
PadBars.GLYPH = { x = -1, y = 2 }
PadBars.CORNERS = { TOPRIGHT = true, TOPLEFT = true, BOTTOMRIGHT = true, BOTTOMLEFT = true }
-- Room between two neighbors in the Row shape, at rest and held, before the
-- size and spacing settings.
PadBars.ROW_GAP = { rest = 5, held = 6 }
-- Each set's own settings, under padBars.sets.<set>.
PadBars.SET_KEYS = { "visible", "heldSize", "restSize", "restAlpha", "spacing", "shape", "empty", "glyphs", "glyphSize",
                     "glyphCorner", "hint", "hintSize", "marks", "markSize" }
-- Which triggers bring a set up, shown under it.
PadBars.TRIGGERS = { left = { "LT" }, right = { "RT" }, bottom = { "LT", "RT" } }
PadBars.HINT = { size = 14, y = 42 }        -- over its set, where the game's own sits
-- Daylight UI's own targeting markers, either side of the top set: the game's
-- picture for what each shoulder button targets, and the button's own picture.
PadBars.MARKS = {
    { key = "left", icon = "LeftShoulderIcon", pad = { "GAMEPAD_SHOULDER_LEFT", "PADLSHOULDER" }, x = -122 },
    { key = "right", icon = "RightShoulderIcon", pad = { "GAMEPAD_SHOULDER_RIGHT", "PADRSHOULDER" }, x = 122 },
}
PadBars.MARK = { size = 28, rest = 0.7, glyph = 12, y = 56 }
PadBars.GLOW = DUI.MEDIA .. "glow.png"
PadBars.BLANK = "Interface\\Buttons\\WHITE8X8"    -- the look repaints or hides each of these

local holder, poller
local sets, copies, hints, marks = {}, {}, {}, {}
local held = "top"
local hushed, watched, wanted, showing = {}, {}, {}, {}
local placed = false
-- Each set's own alpha (how much of it shows), where it starts this move and where it goes.
local seen, seenFrom, seenTo = {}, {}, {}
local setting = false

local function get(key) return DUI:Get("ActionBars", "padBars." .. key) end
-- A set's own setting, its default when a profile has none saved.
local function opt(set, key)
    local v = get("sets." .. set .. "." .. key)
    if v == nil then
        local d = ns.DEFAULTS.padBars.sets[set]
        v = d and d[key]
    end
    return v
end
PadBars.Opt = opt

-- How much of a set shows: Hidden never, Held only while its triggers are down.
local function shownGoal(set)
    local v = opt(set, "visible")
    if v == "hidden" then return 0 end
    if v == "held" then return set == held and 1 or 0 end
    return 1
end

-- Copies every one of a set's own settings onto another, as one change.
function PadBars.CopySet(from, to)
    if from == to then return end
    DUI.Batch(function()
        for _, key in ipairs(PadBars.SET_KEYS) do
            DUI:Set("ActionBars", "padBars.sets." .. to .. "." .. key, opt(from, key))
        end
    end)
end

-- In any profile, like the look on the game's own controller bars: a player
-- with a profile of their own for the controller gets the switch too.
function PadBars.On()
    return Pad.On() == true and get("enabled") ~= false
end
function PadBars.Held() return held end
function PadBars.Copy(set, i) return copies[set] and copies[set][i] end
function PadBars.Set(set) return sets[set] end

local function unitOf()
    local main = _G.GamepadMainActionBarFrame
    local unit = type(main) == "table" and main.PageUnit
    return type(unit) == "table" and type(unit.actionBars) == "table" and unit or nil
end

-- The bar the game shows in a set's spot right now: the set itself, or the bar
-- that has taken its place.
local function barOf(unit, set)
    local normal = unit.actionBars[PadBars.BARS[set]]
    local anchor = unit[PadBars.ANCHORS[set]]
    if type(anchor) == "table" then
        for _, bar in pairs(unit.actionBars) do
            if bar ~= normal and bar:GetParent() == anchor and bar:IsShown() then return bar end
        end
    end
    return normal
end
function PadBars.BarOf(set)
    local unit = unitOf()
    return unit and barOf(unit, set) or nil
end

-- Every bar the game can show in a set's spot, the set itself last.
function PadBars.BarsAt(set)
    local unit, out = unitOf(), {}
    if not unit then return out end
    local normal, anchor = unit.actionBars[PadBars.BARS[set]], unit[PadBars.ANCHORS[set]]
    for _, bar in pairs(unit.actionBars) do
        if type(bar) == "table" and bar ~= normal and bar:GetParent() == anchor and type(bar.actionButtons) == "table" then
            out[#out + 1] = bar
        end
    end
    if type(normal) == "table" and type(normal.actionButtons) == "table" then out[#out + 1] = normal end
    return out
end

-- With one shape for every button (Button shapes other than Mixed) the face
-- buttons take the D-pad's size and spacing, so both halves match: each sits
-- where its mirror on the D-pad side does (MIRROR: face button -> D-pad button).
PadBars.MIRROR = { [5] = 3, [6] = 2, [7] = 1, [8] = 4 }
function PadBars.Even()
    local db = ns.Settings()
    local shape = db and db.padShape
    return shape ~= nil and shape ~= "mixed"
end

local function sizeOf(L, i, k)
    return ((i >= PadBars.ROUND_FROM and not PadBars.Even()) and L.round or L.square) * k
end

-- Where button i of layout L sits (before size and spacing).
local function spotIn(L, i)
    local m = PadBars.Even() and PadBars.MIRROR[i]
    if m then return -L[m][1], L[m][2] end
    return L[i][1], L[i][2]
end

-- The Row shape: all eight in one line through the set's middle, 1 to 8 left
-- to right, each at its own size.
local function rowX(L, i, k, spacing, on)
    local gap = (on and PadBars.ROW_GAP.held or PadBars.ROW_GAP.rest) * k * spacing
    local total = gap * (Pad.BAR_SIZE - 1)
    for j = 1, Pad.BAR_SIZE do total = total + sizeOf(L, j, k) end
    local x = -total / 2
    for j = 1, i - 1 do x = x + sizeOf(L, j, k) + gap end
    return x + sizeOf(L, i, k) / 2
end

-- Where button i of a set sits from the set's middle and how big it is, held
-- (on) or not.
local function layout(set, i, on)
    local L = on and PadBars.HELD or PadBars.REST
    local k = on and opt(set, "heldSize") / 125 or opt(set, "restSize") / 100
    local spacing = opt(set, "spacing") / 100
    if opt(set, "shape") == "row" then
        return rowX(L, i, k, spacing, on), 0, sizeOf(L, i, k)
    end
    local sx, sy = spotIn(L, i)
    return sx * k * spacing, sy * k * spacing, sizeOf(L, i, k)
end

-- How far a set reaches from its middle, to the side and up or down, held (on)
-- or not. A set that only shows while held takes no room at rest, a Hidden one none.
local function reachAt(set, on)
    local v = opt(set, "visible")
    if v == "hidden" or (v == "held" and not on) then return 0, 0 end
    local w, h = 0, 0
    for i = 1, Pad.BAR_SIZE do
        local x, y, size = layout(set, i, on)
        w = math.max(w, math.abs(x) + size / 2)
        h = math.max(h, math.abs(y) + size / 2)
    end
    return w, h
end

-- How far a set's button prompts hang past its bottom (side "BOTTOM") or top
-- edge while they show, held (on) or not, from the corner they sit in.
local function hang(set, on, side)
    local v, glyphs = opt(set, "visible"), opt(set, "glyphs")
    if v == "hidden" or (v == "held" and not on) then return 0 end
    if not (glyphs == "all" or (glyphs == "held" and on)) then return 0 end
    if not string.find(opt(set, "glyphCorner") or "BOTTOMRIGHT", side) then return 0 end
    return math.max(0, opt(set, "glyphSize") / 2 - PadBars.GLYPH.y)
end

-- The most it reaches either way.
local function reach(set)
    local w1, h1 = reachAt(set, true)
    local w0, h0 = reachAt(set, false)
    return math.max(w1, w0), math.max(h1, h0)
end

function PadBars.Tight() return get("tight") == true end

-- How big the game's class buttons are, in the sets' units.
function PadBars.ClassSize()
    local unit = unitOf()
    local b = unit and unit[PadBars.CLASS_BUTTONS.left]
    if type(b) == "table" and b.GetWidth and b.GetEffectiveScale then
        local w, k = b:GetWidth(), b:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if type(w) == "number" and not DUI.IsSecret(w) and w > 0 and type(k) == "number" and k > 0 then
            return w * k
        end
    end
    return PadBars.CLASS.size
end

-- How far a class button's middle is from both triggers' set's middle, to the side.
local function classX()
    local w = reach("bottom")
    return w + PadBars.TIGHT_GAP + PadBars.ClassSize() / 2
end

-- Each set's middle from the group's middle in the Tight layout, as
-- PadBars.SPOTS gives it for the game's.
function PadBars.TightSpots()
    -- [1] held, [0] not.
    local w1, h1, w0, h0 = {}, {}, {}, {}
    for _, set in ipairs(PadBars.SETS) do
        w1[set], h1[set] = reachAt(set, true)
        w0[set], h0[set] = reachAt(set, false)
    end
    -- Two neighbors apart: only one of them can be held at a time.
    local function apart(a, b) return math.max(w1[a] + w0[b], w0[a] + w1[b]) end
    local gap = PadBars.TIGHT_GAP
    local wb, hb = reach("bottom")
    local wt = reach("top")
    local bottom = -PadBars.BOX[2] / 2 + hb
    -- The class buttons beside both triggers' set count as part of it: room is kept
    -- for them whether or not this class has any, so the row doesn't jump when a
    -- pet comes. The sets beside the top one only matter when that reaches under them.
    local cs = PadBars.ClassSize()
    local over = { "top" }
    if wb + gap + cs > wt + gap then over = { "top", "left", "right" } end
    -- Up to the row: both triggers' set held and the row at rest, or one of the row held.
    local up = 0
    for _, set in ipairs(over) do
        -- The row's prompts hanging down and both triggers' hanging up count too.
        local held = math.max(h1.bottom + hang("bottom", true, "TOP"), cs / 2) + h0[set] + hang(set, false, "BOTTOM")
        local rest = math.max(h0.bottom + hang("bottom", false, "TOP"), cs / 2) + h1[set] + hang(set, true, "BOTTOM")
        up = math.max(up, held, rest)
    end
    local row = bottom + up + gap
    return { top = { 0, row }, left = { -(apart("top", "left") + gap), row },
             right = { apart("top", "right") + gap, row }, bottom = { 0, bottom } }
end

function PadBars.Shift()
    local x, y = get("groupX"), get("groupY")
    return type(x) == "number" and x or 0, type(y) == "number" and y or 0
end

local function spotOf(set)
    return PadBars.Tight() and PadBars.TightSpots()[set] or PadBars.SPOTS[set]
end

-- The box the sets' buttons take in the Tight layout from the group's middle
-- (like the game's bars' box, which leaves their labels and markers out), or nil
-- when the layout is off. What starts higher in controller mode clears this box instead of the
-- game's bars (Movers.PadBox).
function PadBars.TightBox()
    if not (PadBars.On() and PadBars.Tight()) then return nil end
    local spots = PadBars.TightSpots()
    -- The class buttons beside both triggers' set.
    local cx, half = classX(), PadBars.ClassSize() / 2
    local by = spots.bottom[2]
    local l, r, b, t = -(cx + half), cx + half, by - half, by + half
    for _, set in ipairs(PadBars.SETS) do
        local w, h = reach(set)
        if w > 0 then
            local x, y = spots[set][1], spots[set][2]
            l, r = math.min(l, x - w), math.max(r, x + w)
            b, t = math.min(b, y - h), math.max(t, y + h)
        end
    end
    return l, r, b, t
end

-- What a button of this set looks like at rest: the game's grown layout while
-- its set is the held one, its small one, dimmed, while another is. as: the set
-- to take as held instead of the one that is.
function PadBars.Goal(set, i, as)
    local on = set == (as or held)
    local x, y, size = layout(set, i, on)
    local alpha = on and 1 or opt(set, "restAlpha") / 100
    -- An empty slot set not to show fades out with the rest of the move.
    local f = copies[set] and copies[set][i]
    if f and f.empty and opt(set, "empty") == false then alpha = 0 end
    return x, y, size, alpha
end

-- The game draws some of its own pictures wider than the button (Back, Inspect),
-- since their art has room around it. The copy keeps the same share.
local function growPic(f)
    local out = (f.grow or 0) * f.icon:GetWidth() / 2
    if f.grown == out then return end
    f.grown = out
    f.specialIcon:ClearAllPoints()
    f.specialIcon:SetPoint("TOPLEFT", f.icon, "TOPLEFT", -out, out)
    f.specialIcon:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", out, -out)
end

local function put(f, x, y, size, alpha)
    local at = f.at
    at.x, at.y, at.size, at.alpha = x, y, size, alpha
    f:SetSize(size, size)
    f:ClearAllPoints()
    f:SetPoint("CENTER", f:GetParent(), "CENTER", x, y)
    f:SetAlpha(alpha * (f.dim or 1))
    growPic(f)
end

-- The game's picture of the button that presses index i, or nil when it has none
-- for this controller: a key's name in words would cover the icon.
local function glyphOf(i)
    local key = GetBindingKey("GAMEPADACTIONBUTTON" .. i) or Pad.BAR_BUTTONS[i]
    local text = ns.Keys.PadGlyph(key)
    if type(text) == "string" and string.find(text, "^|A:") then return text end
end

-- The picture's middle near one of the button's corners.
local function placeGlyph(f, corner)
    if not PadBars.CORNERS[corner] then corner = "BOTTOMRIGHT" end
    if f.corner == corner then return end
    f.corner = corner
    local right, bottom = string.find(corner, "RIGHT") ~= nil, string.find(corner, "BOTTOM") ~= nil
    f.glyph:ClearAllPoints()
    f.glyph:SetPoint("CENTER", f, corner, PadBars.GLYPH.x * (right and 1 or -1), PadBars.GLYPH.y * (bottom and 1 or -1))
end

local function paintGlyph(f)
    local set = f.padSet
    local mode = opt(set, "glyphs")
    local show = mode == "all" or (mode == "held" and set == held)
    local text = show and glyphOf(f.padIndex) or nil
    f.glyph:SetShown(text ~= nil)
    if not text then return end
    placeGlyph(f, opt(set, "glyphCorner"))
    Style.SetTextSize(f.glyph, opt(set, "glyphSize"))
    f.glyph:SetText(text)
end

-- The tooltip the game's own button shows (ActionBarActionButtonMixin:SetTooltip,
-- and GamepadActionBarButtonFlyoutMixin's for a flyout with one spell). The game
-- asks UpdateTooltip again while it's up, so a cooldown counts down in it.
local overCopy      -- the copy under the mouse
local function showTip(f)
    f.UpdateTooltip = nil
    local tip, slot, b = _G.GameTooltip, f:GetAttribute("action"), f.game
    if not tip then return end
    if not slot then
        if tip:GetOwner() == f then tip:Hide() end
        return
    end
    if GetCVar("UberTooltips") == "1" then
        GameTooltip_SetDefaultAnchor(tip, f)
    else
        tip:SetOwner(f, "ANCHOR_RIGHT")
    end
    local single = type(b) == "table" and b.isFlyoutAction and b.spellID or nil
    if type(single) == "number" and not DUI.IsSecret(single) then
        tip:SetSpellByID(single)
    else
        -- Whether it found anything to show, which may be hidden from addons.
        local found = tip:SetAction(slot)
        if DUI.IsSecret(found) or found then f.UpdateTooltip = showTip end
    end
end

local function enterCopy(f)
    overCopy = f
    DUI.SafeCall(showTip, f)
end

local function leaveCopy(f)
    if overCopy == f then overCopy = nil end
    f.UpdateTooltip = nil
    local tip = _G.GameTooltip
    if tip and tip:GetOwner() == f then tip:Hide() end
end

-- The mouse on a copy, told by the unseen button over it (PadClicks.lua).
function PadBars.Enter(f)
    f:LockHighlight()
    enterCopy(f)
end
function PadBars.Leave(f)
    f:UnlockHighlight()
    leaveCopy(f)
end
function PadBars.Press(f, down)
    f.mouseDown = down or nil
    if not down then ns.Skin.SetKeyDown(f, false) end
end

local function makeCopy(parent, set, i)
    -- A check button with no template: every method the bars' look and painters
    -- use, and nothing secure, so it can move in a fight.
    local f = CreateFrame("CheckButton", nil, parent)
    -- Before the look is put on, which adds its own to these.
    f:SetScript("OnEnter", enterCopy)
    f:SetScript("OnLeave", leaveCopy)
    f.padSet, f.padIndex = set, i
    f.at, f.from = {}, {}
    f:SetSize(PadBars.REST.square, PadBars.REST.square)
    -- The parts the bars' painters draw on, named as the game's template names them.
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints(f)
    -- The game's own picture on a button with no slot. Not the icon: the look
    -- crops and repaints that one as a spell's.
    f.specialIcon = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.specialIcon:SetAllPoints(f.icon)
    f.specialIcon:Hide()
    -- The game's ring over a unit's portrait on its targeting bars.
    f.specialOver = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.specialOver:SetAllPoints(f.icon)
    f.specialOver:Hide()
    for _, key in ipairs({ "cooldown", "chargeCooldown", "lossOfControlCooldown" }) do
        f[key] = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
        f[key]:SetAllPoints(f)
    end
    f.Count = Style.Text(f, Style.SIZE.small, "RIGHT")
    f.Count:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    f.HotKey = Style.Text(f, Style.SIZE.tiny, "RIGHT")
    f.Name = Style.Text(f, Style.SIZE.tiny, "CENTER")
    f.HotKey:Hide()
    f.Name:Hide()
    f.Flash = f:CreateTexture(nil, "OVERLAY")
    f.Flash:Hide()
    f.Border = f:CreateTexture(nil, "OVERLAY")
    f.Border:Hide()
    f:SetNormalTexture(PadBars.BLANK)
    f:SetPushedTexture(PadBars.BLANK)
    f:SetHighlightTexture(PadBars.BLANK)
    f:SetCheckedTexture(PadBars.BLANK)
    f.glyph = Style.Text(f, 14, "CENTER")
    placeGlyph(f, "BOTTOMRIGHT")
    -- The light a button gives off as its set comes up.
    f.flash = f:CreateTexture(nil, "OVERLAY")
    f.flash:SetTexture(PadBars.GLOW)
    f.flash:SetBlendMode("ADD")
    f.flash:SetPoint("CENTER")
    f.flash:Hide()
    ns.Skin.SetOwn(f)
    ns.Skin.SetPad(f, i >= PadBars.ROUND_FROM)
    DUI.SafeCall(ns.Skin.Apply, f)
    ns.Buttons.Add(f)
    -- The painters skip a button that can't be seen and mark it stale; a set
    -- that was hidden catches up as it shows again.
    f:SetScript("OnShow", function(self)
        if self.paintStale then
            self.paintStale = nil
            ns.Buttons.Queue(self)
        end
    end)
    -- The mouse only shows its tooltip. After every hover script, the look's
    -- included: setting them turns clicks back on.
    f:SetMouseClickEnabled(false)
    f:SetMouseMotionEnabled(true)
    return f
end

-- Where a set starts: where the game's own set is, or low in the middle of the
-- screen when the game's bars can't be measured.
local function home(set)
    local spot = spotOf(set)
    local dx, dy = PadBars.Shift()
    local main = _G.GamepadMainActionBarFrame
    local cx, cy, k
    if type(main) == "table" and main.GetCenter then
        cx, cy = main:GetCenter()
        k = main:GetEffectiveScale() / UIParent:GetEffectiveScale()
    end
    if type(cx) == "number" and type(cy) == "number" and not DUI.IsSecret(cx) and type(k) == "number" and k > 0 then
        return { "CENTER", nil, "CENTER", cx * k - UIParent:GetWidth() / 2 + spot[1] + dx,
                 cy * k - UIParent:GetHeight() / 2 + spot[2] + dy }
    end
    return { "BOTTOM", nil, "BOTTOM", spot[1] + dx,
             PadBars.HOME + PadBars.BOX[2] / 2 + spot[2] - PadBars.SET_BOX[2] / 2 + dy }
end
PadBars.Home = home

local function build()
    if holder then return end
    holder = CreateFrame("Frame", "DaylightUIPadBars", UIParent)
    PadBars.holder = holder
    holder:SetAllPoints(UIParent)
    holder:EnableMouse(false)
    for _, set in ipairs(PadBars.SETS) do
        local s = CreateFrame("Frame", nil, holder)
        s:SetSize(PadBars.SET_BOX[1], PadBars.SET_BOX[2])
        s:EnableMouse(false)
        sets[set] = s
        -- Never lifted clear of the game's controller bars: these stand in for them.
        -- A set set to Hidden has no handle either.
        DUI.Movers.Register(s, PadBars.MOVERS[set], DUI.L[PadBars.LABELS[set]], function() return home(set) end,
            { active = function() return PadBars.On() and opt(set, "visible") ~= "hidden" end, padHidden = true })
        copies[set] = {}
        for i = 1, Pad.BAR_SIZE do copies[set][i] = makeCopy(s, set, i) end
    end
    for set in pairs(PadBars.TRIGGERS) do
        hints[set] = Style.Text(sets[set], PadBars.HINT.size, "CENTER")
    end
    for _, def in ipairs(PadBars.MARKS) do
        -- On the top set, so they show and fade with it.
        local m = CreateFrame("Frame", nil, sets.top)
        m:SetSize(PadBars.MARK.size, PadBars.MARK.size)
        m:SetPoint("CENTER", sets.top, "CENTER", def.x, PadBars.MARK.y)
        m.icon = m:CreateTexture(nil, "ARTWORK")
        m.icon:SetAllPoints(m)
        m.glyph = Style.Text(m, PadBars.MARK.glyph, "CENTER")
        m.glyph:SetPoint("TOP", m, "BOTTOM", 0, -2)
        m.def = def
        marks[def.key] = m
    end
    local r = holder:CreateTexture(nil, "BACKGROUND")
    r:SetTexture(PadBars.GLOW)
    r:SetBlendMode("ADD")
    r:Hide()
    PadBars.ripple = r
end

-- The trigger labels over their sets; in the Tight layout the top set is over
-- the bottom one, so that one's label goes under it.
local function placeHints()
    for set, t in pairs(hints) do
        local y = PadBars.HINT.y
        if set == "bottom" and PadBars.Tight() then
            local _, h = reach(set)
            y = -(h + opt(set, "hintSize") / 2 + 2)
        end
        t:ClearAllPoints()
        t:SetPoint("CENTER", sets[set], "CENTER", 0, y)
    end
end

-- The game's class buttons and their hints: beside both triggers' set (wherever
-- it stands) in the Tight layout, else where the game had them. They're secure,
-- so only out of combat; they go to a spot on the screen, not onto the set, so the
-- set itself can still move in a fight.
local classHome = {}    -- [frame] = its points before the Tight layout moved it
local function keepHome(f)
    if classHome[f] then return end
    local points = {}
    for i = 1, f:GetNumPoints() do points[i] = { f:GetPoint(i) } end
    classHome[f] = points
end
local function putHome(f)
    local points = classHome[f]
    if not points then return end
    classHome[f] = nil
    f:ClearAllPoints()
    for _, p in ipairs(points) do f:SetPoint(unpack(p)) end
end

function PadBars.PlaceClass()
    local unit = unitOf()
    if not unit then return end
    if InCombatLockdown() then
        DUI.AfterCombat(PadBars.PlaceClass, "actionbars:padclass")
        return
    end
    local s = sets.bottom
    local want = PadBars.On() and PadBars.Tight() and s ~= nil
    -- The set's middle as an offset from a point of the screen: from its own anchor
    -- (it hangs off the screen, by its middle or an edge), so it holds before the
    -- set has been drawn.
    local rp, sx, sy
    if want then
        local point, rel, relPoint, x, y = s:GetPoint(1)
        want = (rel == nil or rel == UIParent) and type(x) == "number" and type(y) == "number"
            and not DUI.IsSecret(x) and type(point) == "string"
        if want then
            local w, h = s:GetWidth(), s:GetHeight()
            rp = relPoint or point
            sx = x + (string.find(point, "LEFT") and w / 2 or (string.find(point, "RIGHT") and -w / 2 or 0))
            sy = y + (string.find(point, "BOTTOM") and h / 2 or (string.find(point, "TOP") and -h / 2 or 0))
        end
    end
    -- Outside the Tight layout they stay on the game's spots, shifted with the group.
    local gx, gy = PadBars.Shift()
    local shift = not want and PadBars.On() and (gx ~= 0 or gy ~= 0)
    for side, key in pairs(PadBars.CLASS_BUTTONS) do
        local b, hint = unit[key], unit[PadBars.CLASS_HINTS[side]]
        if type(b) == "table" and b.SetPoint then
            if shift then
                for _, f in ipairs({ b, hint }) do
                    if type(f) == "table" and f.SetPoint then
                        keepHome(f)
                        local k = UIParent:GetEffectiveScale() / f:GetEffectiveScale()
                        f:ClearAllPoints()
                        for _, p in ipairs(classHome[f]) do
                            -- A hint hung off its button moves with it already.
                            local own = f ~= b and p[2] == b
                            local px, py = tonumber(p[4]) or 0, tonumber(p[5]) or 0
                            f:SetPoint(p[1], p[2], p[3], own and px or px + gx * k, own and py or py + gy * k)
                        end
                    end
                end
            elseif want then
                local ks, kb = s:GetEffectiveScale(), b:GetEffectiveScale()
                local x = (sx + (side == "left" and -1 or 1) * classX()) * ks / kb
                keepHome(b)
                b:ClearAllPoints()
                b:SetPoint("CENTER", UIParent, rp, x, sy * ks / kb)
                if type(hint) == "table" and hint.SetPoint then
                    keepHome(hint)
                    hint:ClearAllPoints()
                    hint:SetPoint("CENTER", b, "CENTER", 0, -PadBars.CLASS.drop)
                end
            else
                putHome(b)
                if type(hint) == "table" then putHome(hint) end
            end
        end
    end
end

local function spotNow(f)
    if type(f) ~= "table" or not f:IsVisible() then return nil end
    local p, rel, rp, x, y = f:GetPoint(1)
    if type(x) ~= "number" or type(y) ~= "number" or DUI.IsSecret(x) or DUI.IsSecret(y) then return nil end
    return { p, rel, rp, x, y }
end
-- The sets to their starting places again (one never moved by hand follows the
-- layout), and what starts higher in controller mode clears them.
-- A shown set that moves (the Tight layout turned on or off, a neighbor's size)
-- glides from where it stood to its new spot, as the rest of Daylight UI moves;
-- the mouse's click spots (PadClicks) are laid again once it has arrived.
PadBars.GLIDE = DUI.Motion.SLOW
local function rehome()
    local was, glided = {}, false
    for _, set in ipairs(PadBars.SETS) do was[set] = spotNow(sets[set]) end
    for _, set in ipairs(PadBars.SETS) do DUI.Movers.Apply(PadBars.MOVERS[set]) end
    for _, set in ipairs(PadBars.SETS) do
        local a, b = was[set], spotNow(sets[set])
        if a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] then
            local dx, dy = a[4] - b[4], a[5] - b[5]
            if math.abs(dx) > 0.5 or math.abs(dy) > 0.5 then
                DUI.Motion.Glide(sets[set], dx, dy, PadBars.GLIDE)
                glided = true
            end
        end
    end
    if glided then C_Timer.After(PadBars.GLIDE, function() ns.PadClicks.Refresh() end) end
    placeHints()
    DUI.SafeCall(PadBars.PlaceClass)
    if DUI.Movers.RefreshPadLift then DUI.Movers.RefreshPadLift() end
end

-- The box the group takes from the game bars' middle, when it isn't the game's
-- own: the Tight layout's, and either one shifted with the group.
DUI.Movers.PadBox = function()
    if not PadBars.On() then return nil end
    local l, r, b, t = PadBars.TightBox()
    local dx, dy = PadBars.Shift()
    if not l then
        if dx == 0 and dy == 0 then return nil end
        l, r, b, t = -PadBars.BOX[1] / 2, PadBars.BOX[1] / 2, -PadBars.BOX[2] / 2, PadBars.BOX[2] / 2
    end
    return l + dx, r + dx, b + dy, t + dy
end

local function each(fn)
    for _, set in ipairs(PadBars.SETS) do
        for i, f in ipairs(copies[set]) do fn(f, set, i) end
    end
end

-- Each picture takes the slot of the game's button it stands for, read off that
-- button, so a page or stance change shows without working the slot out again.
-- A button with no slot shows the game's own picture for it (Interact, Jump).
function PadBars.Sync(force)
    local unit = unitOf()
    if not (unit and holder) then return end
    for _, set in ipairs(PadBars.SETS) do showing[set] = barOf(unit, set) end
    each(function(f, set, i)
        local list = showing[set] and showing[set].actionButtons
        local b = type(list) == "table" and list[i] or nil
        -- The button's ID is its slot; a button with no slot of its own has 0.
        local slot = type(b) == "table" and b:GetID() or nil
        if type(slot) ~= "number" or slot <= 0 then slot = nil end
        if f:GetAttribute("action") ~= slot then
            f:SetAttribute("action", slot)
            ns.Buttons.Moved(f)
            f.UpdateTooltip = nil
        end
        f.game = b
        -- Another spell came under the mouse, or one landed on an empty button.
        if f == overCopy and not f.UpdateTooltip then DUI.SafeCall(showTip, f) end
        if force then f.specialKey = 0 end      -- matches nothing: painted again
    end)
    PadBars.Specials()
end

function PadBars.Hint(set) return hints[set] end
function PadBars.Mark(key) return marks[key] end

local function padGlyph(key)
    local text = ns.Keys.PadGlyph(key)
    if type(text) == "string" and string.find(text, "^|A:") then return text end
end

-- The trigger pictures under the sets, lit under the held one, and the pictures
-- on the targeting markers.
local function paintHints()
    for set, sides in pairs(PadBars.TRIGGERS) do
        local a = padGlyph(Pad.TriggerKey(sides[1]))
        local b = sides[2] and padGlyph(Pad.TriggerKey(sides[2]))
        local t = hints[set]
        t:SetShown(opt(set, "hint") ~= false)
        Style.SetTextSize(t, opt(set, "hintSize"))
        t:SetText(a and (sides[2] and (b and a .. " + " .. b) or a) or "")
        t:SetAlpha(set == held and 1 or math.min(1, opt(set, "restAlpha") / 100 + 0.25))
    end
    local unit = unitOf()
    local markSize = opt("top", "markSize")
    for _, m in pairs(marks) do
        m:SetShown(opt("top", "marks") ~= false)
        m:SetSize(markSize, markSize)
        local game = unit and unit[m.def.icon]
        local atlas = type(game) == "table" and game.GetAtlas and game:GetAtlas() or nil
        if type(atlas) == "string" and m.atlas ~= atlas then
            m.atlas = atlas
            m.icon:SetAtlas(atlas)
        end
        m.glyph:SetText(padGlyph(Pad.GameKey(m.def.pad[1], m.def.pad[2])) or "")
    end
end

-- A button with no slot wears the game's own picture for what it does (Interact,
-- Inspect, Back, Jump). The game changes Interact's with what is in front of
-- you and tells no one, so these are looked at again a few times a second.
function PadBars.Specials()
    if not holder then return end
    each(function(f)
        local b, pic, over = f.game, f.specialIcon, f.specialOver
        local dim = b and wanted[b] and wanted[b] < 1 and PadBars.DIM or 1
        if f.dim ~= dim then
            f.dim = dim
            if f.at.alpha then f:SetAlpha(f.at.alpha * dim) end
        end
        if not b or f:GetAttribute("action") then
            if f.specialKey ~= nil then
                f.specialKey = nil
                pic:Hide()
                over:Hide()
            end
            return
        end
        local special = b.SpecialActionIcon
        local shown = type(special) == "table" and special:IsShown()
        -- How the game made the picture decides how it can be copied. A unit's
        -- portrait is drawn again from the unit; a named piece of a sheet by its
        -- name (by file the whole sheet would show); anything else by its file.
        local unit = shown and b:GetAttribute("type") == "target" and b:GetAttribute("unit") or nil
        local atlas = shown and not unit and special:GetAtlas() or nil
        if type(atlas) ~= "string" or atlas == "" then atlas = nil end
        local from = shown and special or (b.icon and b.icon:IsShown() and b.icon) or nil
        local tex = not (unit or atlas) and from and from:GetTexture() or nil
        if DUI.IsSecret(tex) then tex = nil end
        local key = unit and ("unit:" .. unit) or atlas or tex or false
        local sw, bw = shown and special:GetWidth() or nil, b:GetWidth()
        local grow = 0
        if type(sw) == "number" and type(bw) == "number" and not DUI.IsSecret(sw) and not DUI.IsSecret(bw) and bw > 0 then
            grow = math.max(0, math.min(0.6, sw / bw - 1))
        end
        if f.grow ~= grow then
            f.grow = grow
            growPic(f)
        end
        if tex then pic:SetTexCoord(from:GetTexCoord()) end     -- a raid mark is one cell of a sheet
        if f.specialKey ~= key then
            f.specialKey = key
            f.icon:Hide()
            if unit then
                pic:SetTexCoord(0, 1, 0, 1)
                SetPortraitTexture(pic, unit)
            elseif atlas then
                pic:SetTexCoord(0, 1, 0, 1)
                pic:SetAtlas(atlas)
            else
                pic:SetTexture(tex)
            end
            -- Cut to the button's shape, like its icon.
            for i = pic:GetNumMaskTextures(), 1, -1 do pic:RemoveMaskTexture(pic:GetMaskTexture(i)) end
            for i = 1, f.icon:GetNumMaskTextures() do pic:AddMaskTexture(f.icon:GetMaskTexture(i)) end
            pic:SetShown(key ~= false)
        end
        local ring = b.IconOverlay
        local ringAtlas = shown and type(ring) == "table" and ring:IsShown() and ring:GetAtlas() or nil
        if f.overKey ~= ringAtlas then
            f.overKey = ringAtlas
            if ringAtlas then over:SetAtlas(ringAtlas) end
            over:SetShown(ringAtlas ~= nil)
        end
    end)
    -- Which copies stand for nothing, for the sets that leave empty slots out.
    -- A slot that fills or empties fades in or out.
    local unit, changed = unitOf(), false
    each(function(f, set, i)
        local empty = PadBars.Empty(f, set, i, unit)
        if f.empty ~= empty then
            f.empty = empty
            if opt(set, "empty") == false then changed = true end
        end
    end)
    if changed and placed then
        PadBars.Place(true)
        ns.PadClicks.Soon()
    end
end

local function hasAction(slot)
    local v = HasAction and HasAction(slot)
    if v == nil and C_ActionBar and C_ActionBar.HasAction then v = C_ActionBar.HasAction(slot) end
    return v == true
end

-- A copy with nothing on it: an empty slot, or a button with no slot and no
-- picture of the game's. The top set's own Interact, Inspect, Back and Jump and
-- every button of a bar that has taken a set's place always count.
function PadBars.Empty(f, set, i, unit)
    if set == "top" and i >= PadBars.ROUND_FROM then return false end
    unit = unit or unitOf()
    if unit and showing[set] and showing[set] ~= unit.actionBars[PadBars.BARS[set]] then return false end
    local slot = f:GetAttribute("action")
    if slot then return not hasAction(slot) end
    return not f.specialKey
end

-- The game's buttons at alpha 0, never hidden or moved: they still take every
-- press. The game sets a button's alpha again whenever it swaps sets and a bar's
-- when a targeting button is let go, so each one is put back as that happens.
local function hush(frame, on)
    if type(frame) ~= "table" or not frame.SetAlpha then return end
    hushed[frame] = on or nil
    if on and not watched[frame] then
        watched[frame] = true
        hooksecurefunc(frame, "SetAlpha", function(self, alpha)
            if setting then return end
            -- What the game wants it at is kept: it says a button is switched off,
            -- and it is what comes back when the bars are handed back.
            if type(alpha) == "number" and not DUI.IsSecret(alpha) then wanted[self] = alpha end
            if not hushed[self] then return end
            if type(alpha) == "number" and not DUI.IsSecret(alpha) and alpha <= 0 then return end
            setting = true
            self:SetAlpha(0)
            setting = false
        end)
    end
    setting = true
    frame:SetAlpha(on and 0 or wanted[frame] or 1)
    setting = false
end

-- Whether this is one of the game's buttons made see-through. It still feels the
-- mouse, so its tooltip would show over what looks like empty space.
function PadBars.Unseen(btn) return hushed[btn] == true end

function PadBars.Hush(on)
    local unit = unitOf()
    if not unit then return end
    -- Every bar the game can show, not only the four sets: the ones that take a
    -- set's place would show in the game's spot beside Daylight UI's copy.
    for _, b in pairs(unit.actionBars) do
        if type(b) == "table" then
            hush(b, on)
            for _, button in ipairs(type(b.actionButtons) == "table" and b.actionButtons or {}) do hush(button, on) end
        end
    end
end

local function clamp(p) return p < 0 and 0 or (p > 1 and 1 or p) end
local function lerp(a, b, p) return a + (b - a) * p end

-- Every button to where its set's state puts it. With bloom, the held set
-- springs open, gives off a soft flash and ripple, and the
-- rest ease down. The held set is at full alpha from the first frame.
function PadBars.Place(animate, bloom)
    if not holder then return end
    each(function(f, set, i)
        local at, from, to = f.at, f.from, f.to or {}
        f.to = to
        from.x, from.y, from.size, from.alpha = at.x, at.y, at.size, at.alpha
        to.x, to.y, to.size, to.alpha = PadBars.Goal(set, i)
        paintGlyph(f)
    end)
    for _, set in ipairs(PadBars.SETS) do
        seenTo[set] = shownGoal(set)
        seenFrom[set] = seen[set] or seenTo[set]
    end
    placed = true
    paintHints()
    -- A set that doesn't show gives off no light either.
    local lit = bloom and held ~= "top" and seenTo[held] > 0
    local flash, ripple = lit and get("flash") ~= false, lit and get("ripple") ~= false
    local r, R = PadBars.ripple, PadBars.RIPPLE
    if ripple then
        r:ClearAllPoints()
        r:SetPoint("CENTER", sets[held], "CENTER")
        r:SetVertexColor(Style.Accent())
        r:Show()
    else
        r:Hide()
    end
    local ar, ag, ab = Style.Accent()
    -- Long enough for the last button's flash to cool.
    local total = math.max(Motion.FAST, flash and Motion.SLOW or 0) + (Pad.BAR_SIZE - 1) * PadBars.STEP
    if ripple then total = math.max(total, Motion.SLOW) end
    local function step(t)
        each(function(f, set, i)
            local from, to = f.from, f.to
            local mine = set == held
            local wait = (mine and bloom) and (i - 1) * PadBars.STEP or 0
            local p = from.size and clamp((t - wait) / Motion.FAST) or 1
            local e = mine and Motion.Back(p, PadBars.BACK) or p
            local size = to.size
            if p < 1 then size = lerp(from.size, to.size, e) end
            put(f, p < 1 and lerp(from.x, to.x, e) or to.x, p < 1 and lerp(from.y, to.y, e) or to.y, size,
                (mine or p >= 1) and to.alpha or lerp(from.alpha, to.alpha, p))
            local fp = (mine and flash) and clamp((t - wait) / Motion.SLOW) or 1
            if fp < 1 and t >= wait then
                f.flash:SetSize(size * PadBars.FLASH.grow, size * PadBars.FLASH.grow)
                f.flash:SetVertexColor(ar, ag, ab, PadBars.FLASH.alpha * (1 - fp))
                f.flash:Show()
            else
                f.flash:Hide()
            end
        end)
        -- A set coming up as it is held shows at once, a fight can't wait; any
        -- other change eases. One at 0 is hidden, so nothing of it draws.
        local sp = clamp(t / Motion.FAST)
        for _, set in ipairs(PadBars.SETS) do
            local goal = seenTo[set]
            local a = (set == held and goal >= 1 or sp >= 1) and goal or lerp(seenFrom[set], goal, sp)
            if seen[set] ~= a then
                seen[set] = a
                sets[set]:SetAlpha(a)
                sets[set]:SetShown(a > 0)
            end
        end
        if ripple then
            local rp = clamp(t / Motion.SLOW)
            local d = lerp(R.from, R.to, Motion.Out(rp))
            r:SetSize(d, d)
            r:SetAlpha(R.alpha * (1 - rp))
            if rp >= 1 then r:Hide() end
        end
    end
    if not animate then
        Motion.Tween("padbars", 0, 0, 0)
        step(total)
        return
    end
    Motion.Clock("padbars", total, step)
end

-- Which set the triggers make the held one, as the game's own bars pick it.
function PadBars.Read()
    local lt, rt = Pad.TriggerHeld("LT"), Pad.TriggerHeld("RT")
    return (lt and rt) and "bottom" or (lt and "left") or (rt and "right") or "top"
end

-- The game's controller wheels: the class buttons' and a bar's spell groups
-- (blessings, auras), the hunter's and warlock's pet menus. The one list of
-- them, for PadExtra and PadWheel too.
PadBars.WHEELS = { "GamepadSpellFlyout", "GamepadPetActionFlyout", "GamepadPetSpellFlyout" }
-- Whether the D-pad and face buttons press nothing on the bars now: a window
-- has them (the game's or Daylight UI's), or one of the game's wheels is up.
function PadBars.KeysElsewhere()
    local m = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil
    if type(m) == "table" and m.isUIFocused == true then return true end
    for _, name in ipairs(PadBars.WHEELS) do
        local w = _G[name]
        if type(w) == "table" and type(w.IsShown) == "function" and w:IsShown() then return true end
    end
    return false
end

local elsewhereDown = {}
-- A button held down shades its picture, in the held set only: that is the set
-- the press goes to; none while the buttons are a window's.
local function presses()
    for _, m in pairs(marks) do
        m:SetAlpha(Pad.Down(Pad.GameKey(m.def.pad[1], m.def.pad[2])) and 1 or PadBars.MARK.rest)
    end
    -- A press made there stays unshown until let go (a wheel closes on it).
    local elsewhere = PadBars.KeysElsewhere()
    for i = 1, #Pad.BAR_BUTTONS do
        if not Pad.Down(Pad.BAR_BUTTONS[i]) then elsewhereDown[i] = nil
        elseif elsewhere then elsewhereDown[i] = true end
    end
    for _, set in ipairs(PadBars.SETS) do
        for i, f in ipairs(copies[set]) do
            ns.Skin.SetKeyDown(f, f.mouseDown or (set == held and not elsewhereDown[i] and Pad.Down(Pad.BAR_BUTTONS[i])))
        end
    end
end

local waited, since, page = 0, 0, nil
local function look(_, dt)
    waited = waited + (dt or 0)
    if waited < PadBars.POLL then return end
    since, waited = since + waited, 0
    if since >= PadBars.SPECIALS then
        since = 0
        PadBars.Specials()
    end
    -- Another bar took a set's place, or gave it back.
    local unit = unitOf()
    if unit then
        for _, set in ipairs(PadBars.SETS) do
            if barOf(unit, set) ~= showing[set] then
                PadBars.Sync(true)
                ns.PadClicks.Soon()
                break
            end
        end
    end
    -- The controller bar page changed (LB + RB with the D-pad): the copies take
    -- the new page's slots at once, not only when the held set changes.
    local nowPage = Pad.BarPage and Pad.BarPage() or nil
    if nowPage ~= page then
        page = nowPage
        PadBars.Sync(true)
    end
    local now = PadBars.Read()
    presses()
    if now == held then return end
    held = now
    PadBars.Sync()
    PadBars.Place(true, true)
end
local function lookSafe(self, dt) DUI.SafeCall(look, self, dt) end

-- On or off, from the setting and the controller mode. Off gives the game's bars
-- back as they were.
function PadBars.Refresh()
    local on = PadBars.On()
    if not on then
        if not holder then return end
        holder:Hide()
        poller:SetScript("OnUpdate", nil)
        PadBars.Hush(false)
        DUI.SafeCall(ns.PadSkin.Apply)      -- the game's markers and hints back
        ns.PadClicks.Refresh()
        DUI.SafeCall(PadBars.PlaceClass)    -- the class buttons back where the game had them
        if DUI.Movers.RefreshPadLift then DUI.Movers.RefreshPadLift() end
        return
    end
    build()
    if not poller then
        poller = CreateFrame("Frame")
        PadBars.poller = poller
    end
    holder:Show()
    -- A set never moved follows the game's bars, which Edit Mode can have moved.
    rehome()
    PadBars.Hush(true)
    DUI.SafeCall(ns.PadSkin.Apply)      -- the game's markers and hints make way
    held = PadBars.Read()
    PadBars.Sync()
    PadBars.Place(false)
    poller:SetScript("OnUpdate", lookSafe)
    ns.PadClicks.Refresh()
end

local syncSoon = DUI.Soon(function() if PadBars.On() then DUI.SafeCall(PadBars.Sync) end end)

DUI.On("PadChanged", PadBars.Refresh)
DUI.On("Login", PadBars.Refresh)
-- A set's own setting moves or fades only what it changes, once however many
-- changed together (a whole set copied onto another).
local setsSoon = DUI.Soon(function()
    if not (holder and PadBars.On()) then return end
    for _, set in ipairs(PadBars.SETS) do DUI.Movers.Recheck(PadBars.MOVERS[set]) end
    -- In the Tight layout a set's size moves its neighbors.
    if PadBars.Tight() then rehome() else placeHints() end
    DUI.SafeCall(PadBars.Place, true)
    ns.PadClicks.Refresh()
end)
DUI.On("SettingChanged", function(scope, path)
    if scope ~= "ActionBars" or type(path) ~= "string" then return end
    -- One shape for all changes how wide a set is.
    if path == "padShape" then return setsSoon() end
    if not string.find(path, "^padBars%.") then return end
    if string.find(path, "^padBars%.sets%.") then
        setsSoon()
        return
    end
    PadBars.Refresh()
end)
-- The button look changed (its border, glow, text, colors): the copies are dressed
-- again like every other bar's buttons, then get their own pictures back.
local restyleSoon = DUI.Soon(function()
    if not holder then return end
    for _, set in ipairs(PadBars.SETS) do
        for _, f in ipairs(copies[set] or {}) do DUI.SafeCall(ns.Skin.Apply, f) end
    end
    if PadBars.On() then
        DUI.SafeCall(PadBars.Sync, true)
        DUI.SafeCall(PadBars.Place, false)
    end
end)
DUI.On("ActionButtonLookChanged", restyleSoon)
DUI.On("StyleChanged", function() if PadBars.On() then PadBars.Place(false) end end)
-- A portrait on a targeting bar is drawn again when its unit changes.
local portraitsSoon = DUI.Soon(function() if PadBars.On() then DUI.SafeCall(PadBars.Sync, true) end end)
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "UNIT_PET", "PLAYER_FOCUS_CHANGED" }) do
    DUI.RegisterEvent(event, portraitsSoon)
end
-- These two come for everyone around you, many times a second in a raid. They're
-- skipped only when it's certain no shown portrait moved.
local FACES = { player = true, target = true, focus = true, pet = true }
local function fixedUnit(u)
    return FACES[u] or string.find(u, "^party%d+$") ~= nil or string.find(u, "^raid%d+$") ~= nil
        or string.find(u, "^boss%d+$") ~= nil
end
local function surelyOther(a, b)
    if a == b then return false end
    local ok, same = pcall(UnitIsUnit, a, b)
    return ok and not DUI.IsSecret(same) and same == false
end
local function facesStay(event, unit)
    if type(unit) ~= "string" or DUI.IsSecret(unit) then return false end
    for _, set in ipairs(PadBars.SETS) do
        for _, f in ipairs(copies[set] or {}) do
            local key = f.specialKey
            if DUI.IsSecret(key) then return false end
            local shown = type(key) == "string" and string.match(key, "^unit:(.*)$")
            if shown then
                -- A unit's target moves another unit's face ("targettarget"), or yours.
                if not fixedUnit(shown) then return false end
                if event == "UNIT_TARGET" then
                    if shown == "target" and not surelyOther(unit, "player") then return false end
                elseif not surelyOther(shown, unit) then
                    return false
                end
            end
        end
    end
    return true
end
local function facesMoved(event, unit)
    if PadBars.On() and not facesStay(event, unit) then portraitsSoon() end
end
DUI.RegisterEvent("UNIT_TARGET", facesMoved)
DUI.RegisterEvent("UNIT_PORTRAIT_UPDATE", facesMoved)
-- The game puts its class buttons back when it sets up its bars and when Edit Mode
-- changes them; a hand-moved set moves them along.
local classSoon = DUI.Soon(function() DUI.SafeCall(PadBars.PlaceClass) end)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", classSoon)
DUI.RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", classSoon)
DUI.On("MoverApplied", function(key) if key == PadBars.MOVERS.bottom then classSoon() end end)
DUI.On("UnlockChanged", classSoon)
for _, event in ipairs({ "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "ACTIONBAR_SLOT_CHANGED",
                         "UPDATE_SHAPESHIFT_FORM", "UPDATE_BINDINGS" }) do
    DUI.RegisterEvent(event, syncSoon)
end
