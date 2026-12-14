-- Daylight UI's own controller bars. The game's buttons keep the keys, the slots
-- and every press; they are made see-through, and a plain picture of each one is
-- drawn where the layout puts it. A picture takes no click, so it can move, grow
-- and light up in a fight, which a real action button never can.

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
PadBars.SIZE, PadBars.GAP = 32, 5
-- Each set's middle from the group's middle, and where the group starts.
PadBars.SPOTS = { top = { 0, 141 }, left = { -205, 0 }, right = { 205, 0 }, bottom = { 0, -141 } }
PadBars.HOME = { "BOTTOM", 0, 250 }
PadBars.ROUND_FROM = 5      -- buttons from this index on are a set's face buttons
PadBars.POLL = 0.03         -- seconds between two looks at the controller
PadBars.SPECIALS = 0.2      -- seconds between two looks at the game's own pictures
PadBars.STEP = 0            -- every button of a set springs open together
PadBars.BACK = 2.6          -- how far a button springs past its size before it settles
PadBars.RIPPLE = { from = 10, to = 180, alpha = 0.12 }
PadBars.FLASH = { grow = 1.35, alpha = 0.3 }
PadBars.GLYPH = { x = 3, y = -4 }
-- Which triggers bring a set up, shown under it.
PadBars.TRIGGERS = { left = { "LT" }, right = { "RT" }, bottom = { "LT", "RT" } }
PadBars.HINT = { size = 16, y = -62 }
-- Daylight UI's own targeting markers, either side of the top set: the game's
-- picture for what each shoulder button targets, and the button's own picture.
PadBars.MARKS = {
    { key = "left", icon = "LeftShoulderIcon", pad = { "GAMEPAD_SHOULDER_LEFT", "PADLSHOULDER" }, x = -190 },
    { key = "right", icon = "RightShoulderIcon", pad = { "GAMEPAD_SHOULDER_RIGHT", "PADRSHOULDER" }, x = 190 },
}
PadBars.MARK = { size = 28, rest = 0.7, glyph = 14 }
PadBars.GLOW = DUI.MEDIA .. "glow.png"
PadBars.BLANK = "Interface\\Buttons\\WHITE8X8"    -- the look repaints or hides each of these

local holder, poller
local sets, copies, hints, marks = {}, {}, {}, {}
local held = "top"
local hushed, watched, wanted, showing = {}, {}, {}, {}
local setting = false

local function get(key) return DUI:Get("ActionBars", "padBars." .. key) end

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

-- Where button i sits in a set of this size and gap, from the set's middle: the
-- D-pad's four on the left, the face buttons on the right.
function PadBars.Spot(i, size, gap)
    local st = size + gap
    local round = i >= PadBars.ROUND_FROM
    local mid = (round and 1.55 or -1.55) * st
    local at = round and i - 4 or i
    local up = round and 0.62 * st or (st / 2 + 0.05 * size)
    if at == 1 then return mid - st, 0 end
    if at == 2 then return mid, up end
    if at == 3 then return mid + st, 0 end
    return mid, -up
end

-- What a button of this set looks like at rest: bigger and lit while its set is
-- the held one, smaller and dimmed while another is.
function PadBars.Goal(set, i)
    local on = set == held
    local k = (on and (get("heldSize") or 125) or (get("restSize") or 90)) / 100
    local size = PadBars.SIZE * k
    local x, y = PadBars.Spot(i, size, PadBars.GAP * k)
    return x, y, size, on and 1 or (get("restAlpha") or 45) / 100
end

local function put(f, x, y, size, alpha)
    local at = f.at
    at.x, at.y, at.size, at.alpha = x, y, size, alpha
    f:SetSize(size, size)
    f:ClearAllPoints()
    f:SetPoint("CENTER", f:GetParent(), "CENTER", x, y)
    f:SetAlpha(alpha * (f.dim or 1))
end

-- The game's picture of the button that presses index i, or nil when it has none
-- for this controller: a key's name in words would cover the icon.
local function glyphOf(i)
    local key = GetBindingKey("GAMEPADACTIONBUTTON" .. i) or Pad.BAR_BUTTONS[i]
    local text = ns.Keys.PadGlyph(key)
    if type(text) == "string" and string.find(text, "^|A:") then return text end
end

local function paintGlyph(f)
    local mode = get("glyphs") or "held"
    local show = mode == "all" or (mode == "held" and f.padSet == held)
    local text = show and glyphOf(f.padIndex) or nil
    f.glyph:SetShown(text ~= nil)
    if not text then return end
    Style.SetTextSize(f.glyph, get("glyphSize") or 14)
    f.glyph:SetText(text)
end

local function makeCopy(parent, set, i)
    -- A check button with no template: every method the bars' look and painters
    -- use, and nothing secure, so it can move in a fight. It takes no mouse.
    local f = CreateFrame("CheckButton", nil, parent)
    f:EnableMouse(false)
    f.padSet, f.padIndex = set, i
    f.at, f.from = {}, {}
    f:SetSize(PadBars.SIZE, PadBars.SIZE)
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
    f.glyph:SetPoint("CENTER", f, "BOTTOMRIGHT", PadBars.GLYPH.x - 4, PadBars.GLYPH.y + 6)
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
    return f
end

local function build()
    if holder then return end
    holder = CreateFrame("Frame", "DaylightUIPadBars", UIParent)
    PadBars.holder = holder
    holder:SetSize(2, 2)
    holder:SetPoint(PadBars.HOME[1], UIParent, PadBars.HOME[1], PadBars.HOME[2], PadBars.HOME[3])
    for _, set in ipairs(PadBars.SETS) do
        local s = CreateFrame("Frame", nil, holder)
        s:SetSize(2, 2)
        s:SetPoint("CENTER", holder, "CENTER", PadBars.SPOTS[set][1], PadBars.SPOTS[set][2])
        sets[set] = s
        copies[set] = {}
        for i = 1, Pad.BAR_SIZE do copies[set][i] = makeCopy(s, set, i) end
    end
    for set in pairs(PadBars.TRIGGERS) do
        local t = Style.Text(sets[set], PadBars.HINT.size, "CENTER")
        t:SetPoint("CENTER", sets[set], "CENTER", 0, PadBars.HINT.y)
        hints[set] = t
    end
    for _, def in ipairs(PadBars.MARKS) do
        local m = CreateFrame("Frame", nil, holder)
        m:SetSize(PadBars.MARK.size, PadBars.MARK.size)
        m:SetPoint("CENTER", sets.top, "CENTER", def.x, 0)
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
        end
        f.game = b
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
        t:SetText(a and (sides[2] and (b and a .. " + " .. b) or a) or "")
        t:SetAlpha(set == held and 1 or (get("restAlpha") or 45) / 100 + 0.25)
    end
    local unit = unitOf()
    for _, m in pairs(marks) do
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
    paintHints()
    local lit = bloom and held ~= "top"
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

-- A button held down shades its picture, in the held set only: that is the set
-- the press goes to.
local function presses()
    for _, m in pairs(marks) do
        m:SetAlpha(Pad.Down(Pad.GameKey(m.def.pad[1], m.def.pad[2])) and 1 or PadBars.MARK.rest)
    end
    for _, set in ipairs(PadBars.SETS) do
        for i, f in ipairs(copies[set]) do
            ns.Skin.SetKeyDown(f, set == held and Pad.Down(Pad.BAR_BUTTONS[i]))
        end
    end
end

local waited, since = 0, 0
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
                break
            end
        end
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
        return
    end
    build()
    if not poller then
        poller = CreateFrame("Frame")
        PadBars.poller = poller
    end
    holder:Show()
    PadBars.Hush(true)
    DUI.SafeCall(ns.PadSkin.Apply)      -- the game's markers and hints make way
    held = PadBars.Read()
    PadBars.Sync()
    PadBars.Place(false)
    poller:SetScript("OnUpdate", lookSafe)
end

local syncSoon = DUI.Soon(function() if PadBars.On() then DUI.SafeCall(PadBars.Sync) end end)

DUI.On("PadChanged", PadBars.Refresh)
DUI.On("Login", PadBars.Refresh)
DUI.On("SettingChanged", function(scope, path)
    if scope ~= "ActionBars" or type(path) ~= "string" or not string.find(path, "^padBars%.") then return end
    PadBars.Refresh()
end)
DUI.On("StyleChanged", function() if PadBars.On() then PadBars.Place(false) end end)
-- A portrait on a targeting bar is drawn again when its unit changes.
local portraitsSoon = DUI.Soon(function() if PadBars.On() then DUI.SafeCall(PadBars.Sync, true) end end)
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_TARGET", "UNIT_PORTRAIT_UPDATE", "GROUP_ROSTER_UPDATE", "UNIT_PET",
                         "PLAYER_FOCUS_CHANGED" }) do
    DUI.RegisterEvent(event, portraitsSoon)
end
for _, event in ipairs({ "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "ACTIONBAR_SLOT_CHANGED",
                         "UPDATE_SHAPESHIFT_FORM", "UPDATE_BINDINGS" }) do
    DUI.RegisterEvent(event, syncSoon)
end
