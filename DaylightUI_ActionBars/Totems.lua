-- Totems. The game's active-totem timers (TotemFrame) live under its own player
-- frame, which the unit frames hide, so they move to Daylight UI's: just above its right end,
-- clear of the name tab, unless moved in unlock mode (TIMERS_KEY). They're styled
-- like the buff bar's icons (square element-colored edge, inner shade, time on the
-- top edge, or middle, or bottom). On retail they show what any class puts down
-- (totems, guardians, statues), not only a shaman's. Their size, spacing, time text, sweep and
-- colors come from the Totem timers card (Totems.Timers). The classic totem bar (MultiCastActionBarFrame) takes the stance bar's
-- spot by default, since a shaman has no stance bar. It sits in its own holder
-- (Totems.KIND, settings db.bars.totem) and gets the buttons' skin.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret

local Totems = {}
ns.Totems = Totems

Totems.PLAYER = "DaylightUIFrame_player"
Totems.GAP = 11              -- space above the player frame, room for the time text
Totems.MULTICAST = { "MultiCastSummonSpellButton", "MultiCastRecallSpellButton" }
Totems.TIMERS_KEY = "actionbars.totemtimers"

-- The buff bar's numbers, copied so this works with Buffs disabled.
local BORDER_PX = 2
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TIME_COLOR = DUI.Style.INK.VALUE
-- Where the time sits on the icon, as on the buff bar.
Totems.TIME_SPOTS = { top = "TOP", middle = "CENTER", bottom = "BOTTOM" }
-- Slot order in the game: fire, earth, water, air.
local ELEMENTS = { { 0.9, 0.35, 0.15 }, { 0.6, 0.45, 0.25 }, { 0.2, 0.55, 0.95 }, { 0.7, 0.85, 0.95 } }
local dressed = setmetatable({}, { __mode = "k" })

-- The timers' own settings, with their defaults before the module is ready. The
-- time's size is a setting, never measured: the icon's width is unreliable while
-- the game lays the timers out, and sizing from it came out huge.
function Totems.Timers()
    local db = ns.Settings()
    if type(db) ~= "table" then db = {} end
    local function num(v, d) return type(v) == "number" and v or d end
    return {
        size = num(db.totemTimersSize, 100),
        gap = num(db.totemTimersGap, 2),
        showTime = db.totemTimersShowTime ~= false,
        timePos = Totems.TIME_SPOTS[db.totemTimersTimePos] and db.totemTimersTimePos or "top",
        timeSize = num(db.totemTimersTimeSize, 11),
        swipe = db.totemTimersSwipe ~= false,
        -- Retail fills its totem slots in the order things are put down, for every
        -- class, so a slot says nothing about an element there.
        elements = not DUI.IS_RETAIL and db.totemTimersElements ~= false,
    }
end

-- Only a shaman has the totem bar; for anyone else it's never touched.
-- Whether this character has WoW: Forever's totem bar. Never on retail, which has none.
function Totems.IsShaman()
    if DUI.IS_RETAIL then return false end
    local _, class = UnitClass("player")
    return class == "SHAMAN"
end

-- The classic totem bar is an Edit Mode system: the game swaps its SetPoint,
-- ClearAllPoints and SetScale for Lua of its own that also keeps Edit Mode's
-- record of what the bar is snapped to, and keeps the plain widget calls as
-- SetPointBase and so on. Run from an addon, that Lua leaves the addon's taint in
-- the record. The game's own Edit Mode code reads it later and runs tainted, the
-- totem bar's update with it, until the summon and recall buttons compare a secret
-- cooldown in a fight. So the bar is only moved and scaled with the plain calls.
function Totems.Plain(frame, method)
    local fn = frame[method .. "Base"]
    if type(fn) ~= "function" then fn = frame[method] end
    return fn
end

-- Puts a frame at its spot now, and again the frame after the game's own layout may
-- have moved it (out of combat, since both frames are protected). No hook on its
-- SetPoint: Edit Mode calls that from protected code, and with a hook on the frame
-- the call failed ("attempt to call a nil value", on every layout update).
Totems.PLACE_EVENTS = { "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_ENTERING_WORLD", "UPDATE_MULTI_CAST_ACTIONBAR",
                        "PLAYER_TOTEM_UPDATE", "UPDATE_SHAPESHIFT_FORM", "PLAYER_TALENT_UPDATE" }
local places = {}

local function placeAll()
    for _, place in pairs(places) do DUI.SafeCall(place) end
end

-- Once on the next frame however many events came (no timer per event).
local soon = DUI.Soon(function() DUI.AfterCombat(placeAll, "totems:place") end)

local function pin(frame, place)
    places[frame] = place
    if not Totems.placeWired then
        Totems.placeWired = true
        for _, event in ipairs(Totems.PLACE_EVENTS) do DUI.RegisterEvent(event, soon) end
        -- Leaving Edit Mode puts them back at their Edit Mode spots.
        local em = _G.EditModeManagerFrame
        if type(em) == "table" and em.HookScript then em:HookScript("OnHide", soon) end
        -- The game restacks its bottom bars whenever one shows or hides (a pet, a
        -- form, a fight starting or ending), including the totem bar while it's at
        -- its Edit Mode default, and only through this callback
        -- (EditModeManager.lua UpdateBottomActionBarPositions). With no event for
        -- it, the bar sat at its Edit Mode spot, off its unlock handle, until a
        -- layout was written (Totems.FillLayout, held back while the controller UI
        -- is on or until the reload is taken).
        local R = _G.EventRegistry
        if type(R) == "table" and R.RegisterCallback then
            -- Put back immediately, not on the next frame: the game restacks on
            -- every form change (Ghost Wolf), and a frame late the bar visibly
            -- jumped away and back.
            local function now()
                if InCombatLockdown() then soon() else placeAll() end
            end
            DUI.SafeCall(R.RegisterCallback, R, "EditModeManager.UpdateBottomActionBarPositions", now, Totems)
        end
    end
    DUI.AfterCombat(function() DUI.SafeCall(place) end, "totems:pin:" .. tostring(frame:GetName()))
end

-- Daylight UI's look on the time. The game recolors and refonts it on its own, so this runs
-- again after it does.
local function styleTime(fs, size)
    local S = DUI.Style
    fs:SetFont(S.FontFile(ns.MEDIA.font), size, S.Outline())
    fs:SetShadowOffset(S.TEXT_SHADOW[1], S.TEXT_SHADOW[2])
    fs:SetShadowColor(0, 0, 0, S.TEXT_SHADOW[3])
    DUI.Palette.Paint(fs, "SetTextColor", TIME_COLOR, 1)
end

-- Whether every value is the one kept from last time; the new ones are kept.
local function sameAs(kept, ...)
    local same = true
    for i = 1, select("#", ...) do
        local v = (select(i, ...))
        if kept[i] ~= v then kept[i], same = v, false end
    end
    return same
end

-- Seconds left on a totem slot. nil when the game hides it (secret) or there's no
-- totem.
local function timeLeft(slot)
    if type(slot) ~= "number" or not GetTotemInfo then return nil end
    local _, _, start, duration = GetTotemInfo(slot)
    if isSecret(start) or isSecret(duration) then return nil end
    if type(start) ~= "number" or type(duration) ~= "number" or duration <= 0 then return nil end
    return start + duration - GetTime()
end

-- Daylight UI's time text, formatted like the buff bar ("55s", not the game's "55 s") but
-- rounded like the game (SecondsToTimeAbbrev: minutes, hours and days up, seconds
-- down). In a fight the game's own text shows instead because the time goes secret,
-- and with the buff bar's rounding a totem read 3 m then 2m as combat came and went.
function Totems.Time(left)
    if type(left) ~= "number" or left < 1 then return "" end
    if left >= 86400 then return string.format("%dd", math.ceil(left / 86400)) end
    if left >= 3600 then return string.format("%dh", math.ceil(left / 3600)) end
    if left >= 60 then return string.format("%dm", math.ceil(left / 60)) end
    return string.format("%ds", math.floor(left))
end

-- If the game won't give the time, its own text shows instead.
-- A number that changes exactly when Totems.Time's text does, so the time is only
-- written (and its string made) when it reads differently. 0 = no text.
function Totems.TimeKey(left)
    if type(left) ~= "number" or left < 1 then return 0 end
    if left >= 86400 then return math.ceil(left / 86400) * 4 + 3 end
    if left >= 3600 then return math.ceil(left / 3600) * 4 + 2 end
    if left >= 60 then return math.ceil(left / 60) * 4 + 1 end
    return math.floor(left) * 4
end

local function setTime(d, left)
    local key = Totems.TimeKey(left)
    if d.timeKey == key then return end
    d.timeKey = key
    d.time:SetText(key == 0 and "" or Totems.Time(left))
end

local function tick(btn, d, fs)
    if d.noTime then
        setTime(d, nil)
        if fs then fs:SetAlpha(0) end
        return
    end
    local left = timeLeft(btn.slot or (btn.GetID and btn:GetID()))
    if left then
        setTime(d, left)
        if fs then fs:SetAlpha(0) end
    else
        setTime(d, nil)
        if fs then fs:SetAlpha(1) end
    end
end

-- The space between two timers' borders comes from each timer's width (its icon
-- stays centered), so the game's own layout spaces them as set. Never through the frame's `spacing` or Daylight UI's own call to
-- its Layout: a Daylight UI value on the game's frame taints its layout and
-- PlayerFrame_AdjustAttachments after it (blocked actions in a fight). A button new
-- to the game's pool (or one whose spacing setting just changed) is only resized
-- after the game laid it out at its old width (TotemFrameMixin:Update runs Layout at
-- once), so it reports the difference, and SkinTimers then shifts the timers after
-- it by that (Totems.CloseUp). Pooled buttons keep their width, so the game's later
-- layouts already match.
function Totems.TimerWidth(tf, iconW, T, gap)
    local spacing = type(tf) == "table" and tonumber(rawget(tf, "spacing")) or -6
    return math.floor(iconW + 2 * T + gap - spacing + 0.5)
end

local function fitTimer(btn, d, opts)
    local icon = btn.Icon
    local iconW = icon.GetWidth and icon:GetWidth()
    if not (type(iconW) == "number" and iconW > 0) then iconW = 22 end
    local want = Totems.TimerWidth(btn:GetParent(), iconW, d.T, opts.gap)
    local cur = btn:GetWidth()
    if want > 0 and cur ~= want then
        btn:SetWidth(want)
        return cur - want
    end
    return 0
end

-- The game rounds its sweep with a circle atlas (TotemButtonMixin:OnLoad). The icon
-- is square here, so the sweep is too, over the cropped icon.
local function squareSweep(cd, tex, on)
    if type(cd) ~= "table" or not cd.SetSwipeTexture then return end
    cd:SetSwipeTexture(WHITE, 0, 0, 0, 0.65)
    if cd.SetTexCoordRange then cd:SetTexCoordRange({ x = 0, y = 0 }, { x = 1, y = 1 }) end
    if cd.SetDrawSwipe then cd:SetDrawSwipe(on) end
    cd:ClearAllPoints()
    cd:SetAllPoints(tex)
end

-- A totem timer button. The game's Icon frame holds the texture.
local function skinTotem(btn, opts)
    local icon = btn.Icon
    local tex = type(icon) == "table" and (icon.Texture or icon.texture)
    if type(tex) ~= "table" or not tex.SetTexture then return end
    local d = dressed[btn]
    if not d then
        d = { kept = {}, keptTime = {} }
        dressed[btn] = d
        -- All the game's art on the button and its child frames (round rims, the
        -- dark box behind the time), whatever it's called. Only the icon art stays.
        local function hideArt(frame)
            for _, reg in ipairs({ frame:GetRegions() }) do
                if reg ~= tex and reg.GetObjectType then
                    local kind = reg:GetObjectType()
                    if kind == "Texture" or kind == "MaskTexture" then reg:SetAlpha(0) end
                end
            end
            for _, child in ipairs({ frame:GetChildren() }) do hideArt(child) end
        end
        hideArt(btn)
        -- The game rounds the icon with a mask; buffs are square.
        local n = tex.GetNumMaskTextures and tex:GetNumMaskTextures()
        if type(n) == "number" then
            for i = n, 1, -1 do
                local m = tex:GetMaskTexture(i)
                if type(m) == "table" then tex:RemoveMaskTexture(m) end
            end
        end
        DUI.Style.CropIcon(tex)
        -- The edge is a lean shell (outline, rounded corners, soft shadow) like the
        -- unit frames' auras, on a frame just outside the icon.
        d.ring = CreateFrame("Frame", nil, btn)
        d.ring:SetFrameLevel(icon:GetFrameLevel() + 1)
        d.ring:EnableMouse(false)
        -- Solid black under the art so the world never shows through it.
        d.back = btn:CreateTexture(nil, "BACKGROUND", nil, 0)
        d.back:SetColorTexture(0, 0, 0, 1)
        d.back:SetAllPoints(tex)
        -- The icon is a child frame drawn over the button's own layers, so the
        -- shade and the time sit on a frame above it.
        d.top = CreateFrame("Frame", nil, btn)
        d.top:SetAllPoints(btn)
        d.top:SetFrameLevel(icon:GetFrameLevel() + 3)
        d.shade = d.top:CreateTexture(nil, "ARTWORK", nil, 2)
        d.shade:SetTexture(DUI.MEDIA .. "inner-shadow.png")
        d.shade:SetVertexColor(0, 0, 0, 1)
        d.shade:SetAllPoints(tex)
        d.time = d.top:CreateFontString(nil, "OVERLAY", nil, 7)
        d.time:SetJustifyH("CENTER")
        d.elapsed = 0
        d.top:SetScript("OnUpdate", function(_, dt)
            d.elapsed = d.elapsed + dt
            if d.elapsed < 0.1 then return end
            d.elapsed = 0
            tick(btn, d, d.fs)
        end)
    end
    d.T = DUI.Pixel.Px(btn, BORDER_PX)
    local S = DUI.Style
    local spot = Totems.TIME_SPOTS[opts.timePos]
    local font, outline, shadow, color = S.FontFile(ns.MEDIA.font), S.Outline(), S.TEXT_SHADOW, TIME_COLOR
    -- Every totem event comes through here for every timer, and mostly nothing of
    -- Daylight UI's look moved: then its own pieces are left as they are.
    local settled = sameAs(d.kept, tex, icon.Cooldown, d.T, spot, opts.swipe, opts.timeSize, font, outline,
        shadow[1], shadow[2], shadow[3], color[1], color[2], color[3])
    if not settled then
        d.ring:ClearAllPoints()
        d.ring:SetPoint("TOPLEFT", tex, "TOPLEFT", -d.T, d.T)
        d.ring:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", d.T, -d.T)
    end
    if not d.shell then
        d.shell = DUI.Style.Shell(d.ring, { noBackground = true, noBevel = true, borderPx = BORDER_PX, lean = true })
    end
    d.noTime = not opts.showTime
    d.timeSize = opts.timeSize
    if not settled then
        styleTime(d.time, opts.timeSize)
        d.time:ClearAllPoints()
        d.time:SetPoint("CENTER", tex, spot, 0, 0)
        squareSweep(icon.Cooldown, tex, opts.swipe)
    end
    -- Every update, since the game may re-anchor the time and slots reuse buttons.
    local fs = btn.Duration or btn.duration
    -- The game's own time, kept styled for when Daylight UI's can't show.
    if type(fs) == "table" and fs.SetFont then
        d.fs = fs
        if fs:GetParent() ~= d.top then fs:SetParent(d.top) end
        -- The game gives this text its own color again while it counts down, so the
        -- color goes back on every time, the font only when it changed.
        d.busy = true
        if sameAs(d.keptTime, fs, opts.timeSize, font, outline, shadow[1], shadow[2], shadow[3]) then
            DUI.Palette.Paint(fs, "SetTextColor", color, 1)
        else
            styleTime(fs, opts.timeSize)
        end
        d.busy = nil
        -- Not on retail, where the game never sets either again.
        if not d.hooked and not DUI.IS_RETAIL then
            d.hooked = true
            local function again(self)
                if d.busy then return end
                d.busy = true
                styleTime(self, d.timeSize)
                d.busy = nil
            end
            hooksecurefunc(fs, "SetTextColor", again)
            hooksecurefunc(fs, "SetFontObject", again)
        end
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", tex, spot, 0, 0)
        fs:SetDrawLayer("OVERLAY", 7)
    end
    tick(btn, d, d.fs)
    local lost = fitTimer(btn, d, opts)
    local slot = btn.slot or (btn.GetID and btn:GetID())
    local e = opts.elements and type(slot) == "number" and ELEMENTS[slot]
    if d.shell then
        -- Without element colors the edge wears the shells' own border color.
        if e then
            local r, g, b = DUI.Style.Soften(e[1], e[2], e[3])
            DUI.Style.SetShellColors(d.shell, { r, g, b })
        else
            DUI.Style.SetShellColors(d.shell, nil)
        end
    end
    return lost
end

-- The game just laid the timers out using a button's old width (it was new to its
-- pool). Each timer after it in the game's order (layoutIndex) moves left by what the
-- ones before it lost, and the frame narrows by the total, matching where the game's
-- next layout would place them. Only points and size are touched (plain widget calls
-- that only the game's own next Layout reads, and overwrites); never `spacing` or
-- its Layout.
function Totems.CloseUp(tf, lost)
    local list = {}
    for btn in pairs(lost) do list[#list + 1] = btn end
    for _, child in ipairs({ tf:GetChildren() }) do
        if not lost[child] and type(child.layoutIndex) == "number" and child:IsShown() then list[#list + 1] = child end
    end
    table.sort(list, function(a, b) return (a.layoutIndex or 0) < (b.layoutIndex or 0) end)
    local shift = 0
    for _, btn in ipairs(list) do
        if shift ~= 0 and btn:GetNumPoints() == 1 then
            local p, rel, rp, x, y = btn:GetPoint(1)
            if type(x) == "number" and not isSecret(x) and not isSecret(y) then
                btn:ClearAllPoints()
                btn:SetPoint(p, rel, rp, x - shift, y)
            end
        end
        shift = shift + (lost[btn] or 0)
    end
    if shift ~= 0 and not (InCombatLockdown() and tf:IsProtected()) then tf:SetWidth(tf:GetWidth() - shift) end
end

function Totems.SkinTimers()
    local tf = TotemFrame
    if not tf then return end
    local lost
    local opts = Totems.Timers()
    for _, child in ipairs({ tf:GetChildren() }) do
        local n = skinTotem(child, opts)
        if n and n ~= 0 and child:IsShown() then
            lost = lost or {}
            lost[child] = n
        end
    end
    if lost then Totems.CloseUp(tf, lost) end
end

-- Whether the timers are Daylight UI's to place. Always on WoW: Forever. On retail
-- they hang on the game's player frame (TotemFrame.xml), for every class that puts
-- something down: with that frame hidden behind Daylight UI's they'd show nowhere,
-- so they're taken along. A player who keeps the game's player frame keeps them on
-- it, untouched. Once hidden, that frame stays hidden until a reload.
function Totems.Ours()
    if not DUI.IS_RETAIL or Totems.taken then return true end
    local game = _G.PlayerFrame
    local home = type(game) == "table" and game:GetParent()
    Totems.taken = type(_G[Totems.PLAYER]) == "table" and type(home) == "table" and home ~= UIParent
        and not home:IsShown()
    return Totems.taken
end

-- The unit frames may load after this, and a load in a fight hides the game's frame
-- only when the fight ends, so it's looked at again until the timers are taken.
Totems.TAKE_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_TOTEM_UPDATE" }
function Totems.WaitForTimers()
    if Totems.waiting then return end
    Totems.waiting = true
    local function take()
        if Totems.taken or not Totems.Ours() then return end
        Totems.Apply()
        DUI.Movers.Recheck(Totems.TIMERS_KEY)
    end
    local look = DUI.Soon(function()
        if not Totems.taken then DUI.AfterCombat(function() DUI.SafeCall(take) end, "totems:take") end
    end)
    for _, event in ipairs(Totems.TAKE_EVENTS) do DUI.RegisterEvent(event, look) end
end

-- The timers' toggle (setting totemTimers). Off, they wait in the same hidden frame
-- the bag bar uses, so the game showing them shows nothing.
function Totems.TimersOn()
    if not Totems.Ours() then return false end
    local db = ns.Settings()
    return not (type(db) == "table" and db.totemTimers == false)
end

-- What the timers sit above: Daylight UI's player frame, or on retail the topmost
-- class resource row on it (Holy Power, runes...), so they never cover one. A row
-- keeps its place while it's hidden, so it counts then too.
function Totems.Under(player)
    local top, pieces = player, DUI.IS_RETAIL and player.pieces
    if type(pieces) ~= "table" then return top end
    local _, class = UnitClass("player")
    for _, piece in ipairs(pieces) do
        local row = piece.resourceRow
        local cfg = type(row) == "table" and row.cfg
        if type(cfg) == "table" and row.at == "player" and cfg.side ~= "below" and cfg.enabled == true
            and DUI.ResourceKinds.Applies(row.kind, class) then top = row end
    end
    return top
end

-- The timers' spot: a saved spot from unlock mode, else above Daylight UI's player frame (only
-- the default needs it).
local function placeTimers(tf, player)
    if not Totems.TimersOn() then
        tf:SetParent(ns.Hide.parent)
        return
    end
    tf:SetParent(UIParent)
    tf:SetScale(Totems.Timers().size / 100)
    tf:ClearAllPoints()
    local saved = DUI.DB.Positions()[Totems.TIMERS_KEY]
    if saved then
        local r = tf:GetEffectiveScale() / UIParent:GetEffectiveScale()
        tf:SetPoint("CENTER", UIParent, "CENTER", saved[1] / r, saved[2] / r)
    elseif player then
        tf:SetPoint("BOTTOMRIGHT", Totems.Under(player), "TOPRIGHT", 0, Totems.GAP)
    end
end

-- Spreads the totem bar's buttons out from the first (which keeps whatever spot the
-- game gives it on the bar) by the spacing, across or down. shape = the bar's
-- settings (the caller scales the bar).
function Totems.LayoutBar(mc, shape)
    local pad = shape.pad or 2
    local prev
    for i = 1, 12 do
        local b = _G["MultiCastActionButton" .. i]
        local over = i > 4 and _G["MultiCastActionButton" .. (i - 4)]
        if type(b) == "table" and b.SetPoint and over then
            -- The second and third totem sets lie over the same 4 slots as the first.
            b:ClearAllPoints()
            b:SetPoint("CENTER", over, "CENTER", 0, 0)
        elseif type(b) == "table" and b.SetPoint then
            if prev then
                b:ClearAllPoints()
                if shape.vertical then
                    b:SetPoint("TOP", prev, "BOTTOM", 0, -pad)
                else
                    b:SetPoint("LEFT", prev, "RIGHT", pad, 0)
                end
            end
            prev = b
            -- The slot button under it (with its own backdrop art) follows, or it
            -- peeks out where the spacing differs from the game's.
            local slot = _G["MultiCastSlotButton" .. i]
            if type(slot) == "table" and slot.SetPoint then
                slot:ClearAllPoints()
                slot:SetPoint("CENTER", b, "CENTER", 0, 0)
            end
        end
    end
end

-- The totem bar in Daylight UI's Edit Mode layout. At the game's default spot it counts as one
-- of the game's bottom bars (EditModeUtil.GetBottomActionBars), and the game
-- restacks those whenever one shows or hides, such as when a fight starts or ends.
-- That took the totem bar out of Daylight UI's holder to its own spot until Daylight UI's pin put it
-- back after the fight. Off its default, the game leaves it alone. The spot written
-- is the holder's own default (like the Extra Abilities button's, Bars.FillExtra),
-- so wherever the game puts its bar back (that restack, or its own updates
-- re-hanging the summon button, first slot and pages, MultiCastActionBarFrame.lua)
-- it lands where Daylight UI's is. The game's own default sits over the middle of the action
-- bars; 1.6.8 and earlier wrote that one, so it counts as outdated (OLD_SPOT) and
-- is rewritten once.
Totems.OLD_SPOT = { point = "RIGHT", relativePoint = "BOTTOM", offsetX = -28, offsetY = 128 }

local function totemEntry(layout)
    local sys = Enum.EditModeSystem and Enum.EditModeSystem.TotemActionBar
    return sys ~= nil and DUI.EditMode.FindSystem(layout, sys, nil) or nil
end

local function atOldSpot(entry)
    local a, o = entry.anchorInfo, Totems.OLD_SPOT
    return type(a) == "table" and a.point == o.point and a.relativePoint == o.relativePoint
        and a.offsetX == o.offsetX and a.offsetY == o.offsetY
end

local function wantsWrite(entry)
    return entry ~= nil and (entry.isInDefaultPosition or atOldSpot(entry))
end

function Totems.FillLayout(layout)
    local entry = totemEntry(layout)
    if not wantsWrite(entry) then return end
    local d = ns.Shape.Defaults().totem
    -- Edit Mode's offsets are in the bar's own scale (Daylight UI's, from the bar's size).
    local mc = _G.MultiCastActionBarFrame
    local r = 1
    if type(mc) == "table" and mc.GetEffectiveScale then
        r = mc:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if not (r > 0) then r = 1 end
    end
    DUI.EditMode.Anchor(entry, d.point, d.rel or d.point, d.x / r, d.y / r)
end

-- False while the saved layout still has it at the game's default spot. Only a
-- shaman has the bar, so nobody else is asked to reload for it.
function Totems.LayoutCurrent(layout)
    if not Totems.IsShaman() then return true end
    return not wantsWrite(totemEntry(layout))
end

-- The game frames each totem slot in its element's color (overlayTex on the
-- action button and the slot button under it, and the slot's background).
-- The skin's shell is the button's look, as on the action bars.
Totems.ELEMENT_ART = { "overlayTex", "background" }

function Totems.HideElementArt(b)
    if type(b) ~= "table" then return end
    for _, key in ipairs(Totems.ELEMENT_ART) do
        local r = b[key]
        if type(r) == "table" and r.SetAlpha then r:SetAlpha(0) end
    end
end

-- The totem pick list's buttons wear the totem bar's skin. The game makes them
-- as the list opens (MultiCastFlyoutButton1, 2...), so this runs after each
-- of the game's refills. Its strip behind them (top, middle) goes, as the
-- bar's own art does.
local flyoutSkinned = setmetatable({}, { __mode = "k" })

-- The list's "no totem" choice has no spell. The game draws it with a piece of
-- the totem bar's art sheet, which reads as clutter in the skin, so it shows as
-- an empty slot. Seen in game (2.4.0): texture 310727; every spell has its icon.
Totems.BAR_ART = 310727
function Totems.IsNoTotem(b)
    local icon = type(b) == "table" and b.icon
    if type(icon) ~= "table" or not icon.GetTexture then return false end
    local tex = icon:GetTexture()
    return tex == Totems.BAR_ART or tex == tostring(Totems.BAR_ART)
end
function Totems.SkinFlyout()
    local flyout = _G.MultiCastFlyoutFrame
    if type(flyout) ~= "table" then return end
    for _, key in ipairs({ "top", "middle" }) do
        local r = flyout[key]
        if type(r) == "table" and r.SetAlpha then r:SetAlpha(0) end
    end
    local i = 1
    local b = _G.MultiCastFlyoutButton1
    while type(b) == "table" do
        if not flyoutSkinned[b] then
            flyoutSkinned[b] = true
            ns.Skin.SetBar(b, "totem")
            ns.Skin.SetEmptyTest(b, Totems.IsNoTotem)
            ns.Skin.Apply(b)
        end
        -- The game sets each button's picture as the list opens.
        ns.Skin.UpdateEmpty(b, true)
        i = i + 1
        b = _G["MultiCastFlyoutButton" .. i]
    end
end

-- The pick list's open and close arrows are tabs like the info panel's fold
-- tab (InfoPanel Panel.lua): a small shelled box lying flat with the chevron
-- (the art points down) in the label ink, lit to the accent under the mouse. The
-- list opens upward: open points up, close down. The game's arrows are pieces
-- of the bar's art sheet (normalTexture and the highlight).
Totems.ARROW = 12
Totems.TAB = { 34, 14 }
Totems.ARROWS = { Open = math.pi, Close = 0 }

function Totems.SkinArrows()
    local W, Style = DUI.Widgets, DUI.Style
    if not (W and W.Icon and Style) then return end
    for which, turn in pairs(Totems.ARROWS) do
        local b = _G["MultiCastFlyoutFrame" .. which .. "Button"]
        if type(b) == "table" and b.CreateTexture then
            local art = { b.normalTexture, b.GetNormalTexture and b:GetNormalTexture(),
                b.GetHighlightTexture and b:GetHighlightTexture() }
            for _, r in pairs(art) do
                if type(r) == "table" and r.SetAlpha then r:SetAlpha(0) end
            end
            if not Totems.chevrons then Totems.chevrons = {} end
            local chev = Totems.chevrons[which]
            if not chev then
                -- The tab sits behind the button, which keeps the clicks.
                local tab = CreateFrame("Frame", nil, b)
                tab:SetSize(Totems.TAB[1], Totems.TAB[2])
                tab:SetPoint("CENTER", b, "CENTER", 0, 0)
                tab:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
                Style.Shell(tab)
                chev = W.Icon(b, "ui-chevron.png", Totems.ARROW, Style.INK.LABEL, "OVERLAY")
                chev:SetPoint("CENTER", b, "CENTER", 0, 0)
                chev:SetRotation(turn)
                chev.tab = tab
                Totems.chevrons[which] = chev
                b:HookScript("OnEnter", function() chev:SetVertexColor(Style.Accent()) end)
                b:HookScript("OnLeave", function() W.Tint(chev, Style.INK.LABEL) end)
            end
        end
    end
end

function Totems.Apply()
    if not Totems.Ours() then return Totems.WaitForTimers() end
    local tf = TotemFrame
    local player = _G[Totems.PLAYER]
    if tf then
        if not Totems.timersMoverRegistered then
            Totems.timersMoverRegistered = true
            DUI.Movers.Register(tf, Totems.TIMERS_KEY, "Totem Timers", nil, { proxy = true,
                minW = 150, minH = 40, active = Totems.TimersOn,
                onMoved = function()
                    DUI.AfterCombat(function() placeTimers(tf, _G[Totems.PLAYER]) end, "totems:timers")
                end })
            -- A resource row that moves, hides or grows takes the timers above it along.
            if DUI.IS_RETAIL then
                DUI.On("SettingChanged", function(scope, path)
                    if scope == "UnitFrames" and type(path) == "string" and string.find(path, "^resources%.") then soon() end
                end)
            end
        end
        -- The game's managed-frame system pulls the timers back under its (hidden)
        -- player frame every time they show, so they vanished with each new totem.
        -- This flag tells it to leave them alone (a plain field, not a hook). It's
        -- still a Daylight UI value the game reads as a timer shows, and it's the only
        -- one left; in a fight nothing else keeps them out of its hidden player frame.
        tf.ignoreFramePositionManager = true
        pin(tf, function() placeTimers(tf, _G[Totems.PLAYER]) end)
        if not Totems.showHooked then
            Totems.showHooked = true
            tf:HookScript("OnShow", soon)
        end
        Totems.SkinTimers()
        if not Totems.hooked then
            Totems.hooked = true
            -- The game creates timer buttons as totems go down, in the frame's
            -- Update, which runs from its own OnEvent, the pet frame showing or
            -- hiding, and the player frame's art swap (TotemFrame.lua, PetFrame.lua,
            -- PlayerFrame.lua). Follow those, never with a hook on the frame's
            -- methods.
            local function again() Totems.SkinTimers() end
            tf:HookScript("OnEvent", again)
            local pet = _G.PetFrame
            if type(pet) == "table" and pet.HookScript then
                pet:HookScript("OnShow", again)
                pet:HookScript("OnHide", again)
            end
            if type(PlayerFrame_ToPlayerArt) == "function" then hooksecurefunc("PlayerFrame_ToPlayerArt", again) end
        end
    end
    if DUI.IS_RETAIL then return end      -- no totem bar there
    DUI.SafeCall(ns.TotemSets.Skin)
    local mc = Totems.IsShaman() and MultiCastActionBarFrame
    if mc then
        for i = 1, 12 do
            local b = _G["MultiCastActionButton" .. i]
            if b then ns.Skin.SetBar(b, "totem"); ns.Skin.Apply(b) end
            Totems.HideElementArt(b)
        end
        for i = 1, 4 do Totems.HideElementArt(_G["MultiCastSlotButton" .. i]) end
        for _, name in ipairs(Totems.MULTICAST) do
            if _G[name] then ns.Skin.SetBar(_G[name], "totem"); ns.Skin.Apply(_G[name]) end
        end
        -- The totem pick list opens over whatever sits beside the bar, such as a
        -- Cooldown Manager icon's glow. It's a plain frame, so this is safe.
        local flyout = _G.MultiCastFlyoutFrame
        if type(flyout) == "table" and flyout.SetFrameStrata then
            flyout:SetFrameStrata("DIALOG")
            Totems.SkinFlyout()
            Totems.SkinArrows()
            -- The game refills the list after each toggle, and calls Show() on
            -- a list already open, so OnShow misses a switch between slots.
            if not Totems.flyoutHooked and type(MultiCastFlyoutFrame_ToggleFlyout) == "function" then
                Totems.flyoutHooked = true
                hooksecurefunc("MultiCastFlyoutFrame_ToggleFlyout", Totems.SkinFlyout)
            end
        end
    end
end

-- The game moves the bar itself along with its bottom bars whenever one shows or
-- hides (a form like Ghost Wolf, a fight starting or ending) while it's at its Edit
-- Mode default (EditModeManager.lua UpdateBottomActionBarPositions), and in a fight
-- nothing may put it back. So its buttons hang on a stand-in frame with the bar's
-- size and scale, sitting where the bar sits in the holder. Each child the game
-- anchored to the bar is anchored the same way to the stand-in, so the game moving
-- the bar moves nothing visible. The game re-anchors them to the bar on its own
-- updates (MultiCastActionBarFrame.lua, the summon button's), which come with
-- UPDATE_MULTI_CAST_ACTIONBAR, one of PLACE_EVENTS, so this runs again after.
function Totems.Hold(mc, holder)
    local st = Totems.stand
    if not st then
        st = CreateFrame("Frame", nil, holder)
        Totems.stand = st
    end
    st:SetScale(mc:GetScale())
    st:SetSize(mc:GetWidth(), mc:GetHeight())
    st:ClearAllPoints()
    st:SetPoint("CENTER", holder, "CENTER", Totems.standX or 0, Totems.standY or 0)
    for _, child in ipairs({ mc:GetChildren() }) do
        local n = child:GetNumPoints()
        local pts = {}
        local moved = false
        for i = 1, n do
            local p, rel, rp, x, y = child:GetPoint(i)
            if rel == mc then rel, moved = st, true end
            pts[i] = { p, rel, rp, x, y }
        end
        if moved then
            child:ClearAllPoints()
            for _, q in ipairs(pts) do child:SetPoint(q[1], q[2], q[3], q[4], q[5]) end
        end
    end
end

-- The edges of the totem bar's shown buttons (left, right, bottom, top), in the
-- bar's own scale. The game's bar runs past its last button, so its size isn't
-- theirs. nil until the game has placed them.
function Totems.Span()
    local l, r, b, t
    local function add(f)
        if type(f) ~= "table" or not f.GetLeft or not f:IsShown() then return end
        local fl, fr, fb, ft = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
        if not (fl and fr and fb and ft) then return end
        l, r = math.min(l or fl, fl), math.max(r or fr, fr)
        b, t = math.min(b or fb, fb), math.max(t or ft, ft)
    end
    for _, name in ipairs(Totems.MULTICAST) do add(_G[name]) end
    for i = 1, 4 do add(_G["MultiCastActionButton" .. i]) end
    if l then return l, r, b, t end
end

-- Centers the shown buttons in the holder by moving the stand-in they hang on.
-- Returns their width and height in the bar's scale, or nil until they're placed.
local function fitStand()
    local st = Totems.stand
    local l, r, b, t = Totems.Span()
    if not (st and l) then return nil end
    local sl, sr, sb, stop = st:GetLeft(), st:GetRight(), st:GetBottom(), st:GetTop()
    if not (sl and sr and sb and stop) then return nil end
    -- The buttons sit off the stand-in's center by a fixed amount, so the
    -- stand-in sits off the holder's center by the opposite.
    Totems.standX = ((sl + sr) - (l + r)) / 2
    Totems.standY = ((sb + stop) - (b + t)) / 2
    local _, holder = st:GetPoint(1)
    st:ClearAllPoints()
    st:SetPoint("CENTER", holder, "CENTER", Totems.standX, Totems.standY)
    return r - l, t - b
end

-- Puts the game's bar exactly where the stand-in is. The game hangs its first
-- buttons back on the bar on every update, in a fight too, so with the two apart
-- the buttons jumped until the stand-in could take them back.
local function placeBar(mc, holder)
    Totems.Plain(mc, "ClearAllPoints")(mc)
    Totems.Plain(mc, "SetPoint")(mc, "CENTER", holder, "CENTER", Totems.standX or 0, Totems.standY or 0)
end

-- The totem kind: the game's totem bar itself goes in Daylight UI's holder, centered and
-- scaled, and LayoutBar spaces and orients its buttons. Whether it shows stays the
-- game's call (only with totems known). It has no buttons of its own for Bars.lua;
-- the skin is applied by Totems.Apply.
Totems.KIND = {
    Setup = function(def, holder)
        local mc = _G.MultiCastActionBarFrame
        if type(mc) ~= "table" or not Totems.IsShaman() then return {} end
        mc:SetParent(holder)
        -- The game shows, hides and places its buttons only on these
        -- (MultiCastActionBarFrame_Update). Until it has, all six count as shown and a
        -- bar laid out at login has room for every one. So it's laid out again the
        -- frame after, and the unlock handle and the bar's panel follow.
        local function fit()
            -- The rows of every totem set follow these events on their own.
            if not ns.TotemSets.Holding() then ns.Bars.LayoutBar(def) end
        end
        local refit = DUI.Soon(function()
            DUI.AfterCombat(function() DUI.SafeCall(fit) end, "totems:fit")
            DUI.Movers.Recheck(ns.Bars.MoverKey(def))
            ns.Bars.PaintBacksSoon()
        end)
        for _, event in ipairs({ "UPDATE_MULTI_CAST_ACTIONBAR", "PLAYER_ENTERING_WORLD" }) do
            DUI.RegisterEvent(event, refit)
        end
        ns.TotemSets.Setup(holder)
        pin(mc, function()
            -- Every totem set showing as rows of Daylight UI's own: the game's bar waits
            -- parked with the game's other bars.
            if ns.TotemSets.Holding() then
                if mc:GetParent() ~= ns.Park.Frame() then mc:SetParent(ns.Park.Frame()) end
                return
            end
            -- A load in a fight can't put the bar in its holder, and something else may
            -- move it out later. Outside the holder the bar's fade never reaches it.
            if mc:GetParent() ~= holder then mc:SetParent(holder) end
            placeBar(mc, holder)
            Totems.Hold(mc, holder)
        end)
        return {}
    end,
    Count = function() return 1 end,
    Base = function() return ns.Shape.SMALL_BUTTON end,
    Layout = function(_, holder, cfg)
        local mc = _G.MultiCastActionBarFrame
        if type(mc) ~= "table" or not Totems.IsShaman() then
            holder:SetSize(1, 1)
            return
        end
        -- Every totem set at once (TotemSets.lua), when the shaman knows a Call.
        local Sets = ns.TotemSets
        if Sets.On() then
            local sw, sh = Sets.Layout(holder, cfg)
            if sw then
                if mc:GetParent() ~= ns.Park.Frame() then mc:SetParent(ns.Park.Frame()) end
                holder:SetSize(math.max(sw, 1), math.max(sh, 1))
                return
            end
        else
            Sets.HideAll()
        end
        if mc:GetParent() ~= holder then
            mc:SetParent(holder)
            placeBar(mc, holder)
        end
        local s = cfg.size / 100
        Totems.Plain(mc, "SetScale")(mc, s)
        Totems.LayoutBar(mc, cfg)
        local w, h
        if not InCombatLockdown() then
            Totems.Hold(mc, holder)
            w, h = fitStand()
            placeBar(mc, holder)
        end
        if w then
            w, h = w * s, h * s
        else
            w, h = mc:GetWidth() * s, mc:GetHeight() * s
            if cfg.vertical then w, h = h, w end
        end
        holder:SetSize(math.max(w, 1), math.max(h, 1))
    end,
    -- A handle only while the game shows the bar: a shaman with totems on it (the
    -- game's HasMultiCastActionBar; with none it only shows in Edit Mode).
    -- Rechecked as the game fills it (Totems.WatchInUse).
    InUse = function()
        if ns.TotemSets.Holding() then return true end
        return Totems.IsShaman() and type(HasMultiCastActionBar) == "function" and HasMultiCastActionBar() == true
    end,
    Rule = function() return "[petbattle][vehicleui][overridebar] hide; " end,
    Caps = { show = "totem" },
}
