-- The inspected player's model in the middle of the gear page: a PlayerModel set to the
-- unit, like the game's InspectModelFrame (Camelot InspectPaperDollFrame.xml:
-- PlayerModel + SetUnit). The character model's scene setup (SetUpCharacterSheetScene)
-- only works for the player. Behind it, the character window's soft glow in their class
-- color and a shadow at the feet. Drag to turn, easing out after release.

local _, DUI = ...
DUI.Inspect = DUI.Inspect or {}
local ns = DUI.Inspect

local Model = {}
ns.Model = Model

Model.TURN = 0.012      -- radians per pixel dragged
Model.SETTLE = 0.88     -- fraction of turn speed kept each frame after release
Model.STOP = 0.0005
Model.GLOW = DUI.MEDIA .. "char-glow.png"
Model.GLOW_ALPHA = 0.3
Model.GLOW_W, Model.GLOW_H = 1.0, 0.95
Model.GLOW_UP = 0.04
Model.SHADOW_ALPHA = 0.6
Model.SHADOW_W, Model.SHADOW_H = 0.5, 26
Model.FEET = 0.12
-- Retail: the wheel zooms in as on the game's model (its own steps and limits), and
-- someone too far away to draw shows their faction's crest instead.
Model.ZOOM_STEP, Model.ZOOM_MAX = 0.15, 0.7
Model.CREST = { Alliance = "Interface\\Timer\\Alliance-Logo", Horde = "Interface\\Timer\\Horde-Logo", Neutral = "Interface\\Timer\\Panda-Logo" }
Model.CREST_SIZE = 200

local function place()
    local h = Model.holder
    if not h then return end
    local w, ht = h:GetWidth() or 0, h:GetHeight() or 0
    h.glow:ClearAllPoints()
    h.glow:SetPoint("CENTER", h, "CENTER", 0, ht * Model.GLOW_UP)
    h.glow:SetSize(w * Model.GLOW_W, ht * Model.GLOW_H)
    h.shadow:ClearAllPoints()
    h.shadow:SetPoint("CENTER", h, "BOTTOM", 0, ht * Model.FEET)
    h.shadow:SetSize(w * Model.SHADOW_W, Model.SHADOW_H)
end

local function turn(m, elapsed)
    if m.dragX then
        local x = GetCursorPosition()
        local d = (x - m.dragX) * Model.TURN
        m.dragX = x
        m.speed = d / math.max(elapsed or 0, 0.001)
        m.facing = (m.facing or 0) + d
    elseif m.speed and math.abs(m.speed) > Model.STOP then
        m.speed = m.speed * Model.SETTLE
        m.facing = (m.facing or 0) + m.speed * (elapsed or 0)
    else
        m.speed = 0
        return
    end
    m:SetFacing(m.facing)
end

function Model.Build(parent)
    local h = CreateFrame("Frame", nil, parent)
    Model.holder = h
    h.glow = h:CreateTexture(nil, "BACKGROUND")
    h.glow:SetTexture(Model.GLOW)
    h.glow:SetAlpha(Model.GLOW_ALPHA)
    h.shadow = h:CreateTexture(nil, "BORDER")
    h.shadow:SetTexture(Model.GLOW)
    h.shadow:SetVertexColor(0, 0, 0, Model.SHADOW_ALPHA)
    h:SetScript("OnSizeChanged", place)
    local ok, m = DUI.SafeReturn(CreateFrame, "PlayerModel", nil, h)
    if ok and type(m) == "table" then
        m:SetAllPoints(h)
        m:EnableMouse(true)
        m:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then self.dragX = GetCursorPosition() end
        end)
        m:SetScript("OnMouseUp", function(self) self.dragX = nil end)
        m:SetScript("OnHide", function(self) self.dragX, self.speed = nil, 0 end)
        m:SetScript("OnUpdate", turn)
        Model.model = m
        if DUI.IS_RETAIL then
            h.crest = h:CreateTexture(nil, "ARTWORK")
            h.crest:SetSize(Model.CREST_SIZE, Model.CREST_SIZE)
            h.crest:SetPoint("CENTER", h, "CENTER", 0, 0)
            h.crest:Hide()
            m:EnableMouseWheel(true)
            m:SetScript("OnMouseWheel", function(_, delta) Model.Wheel(delta) end)
        end
    end
    place()
    return h
end

-- Ctrl and the wheel stay the window's own size.
function Model.Wheel(delta)
    local f = ns.Window.frame
    if IsControlKeyDown and IsControlKeyDown() then
        if f and f.wheelScale then f.wheelScale(delta) end
        return
    end
    local m = Model.model
    local from = m.zoom or 0
    m.zoom = math.max(0, math.min(Model.ZOOM_MAX, from + delta * Model.ZOOM_STEP))
    if m.zoom == from then return end
    DUI.Motion.Tween(m, m.zoomNow or from, m.zoom, DUI.Motion.FAST, function(v)
        m.zoomNow = v
        m:SetPortraitZoom(v)
    end)
end

-- Controller: the right stick turns and zooms them, at the game's speeds. Only read, never
-- bound: binding it from an addon breaks the game's own controller keys.
Model.STICK_TURN, Model.STICK_ZOOM = math.pi, 0.45   -- a second, pushed all the way
Model.STICK_DEAD = 0.15
function Model.Stick(_, elapsed)
    local f, m, G = ns.Window.frame, Model.model, C_GamePad
    if not (f and DUI.Pad.focused == f and m:IsShown() and type(G) == "table" and G.GetDeviceMappedState) then return end
    local state = G.GetDeviceMappedState()
    local at = type(G.StickConfigNameToIndex) == "function" and G.StickConfigNameToIndex("Right") or 1
    local s = type(state) == "table" and type(state.sticks) == "table" and state.sticks[(at or 1) + 1]
    if type(s) ~= "table" then return end
    local x, y = s.x or 0, s.y or 0
    if math.abs(x) > Model.STICK_DEAD then
        m.facing = (m.facing or 0) + x * Model.STICK_TURN * elapsed
        m:SetFacing(m.facing)
    end
    if math.abs(y) > Model.STICK_DEAD then
        m.zoom = math.max(0, math.min(Model.ZOOM_MAX, (m.zoom or 0) + y * Model.STICK_ZOOM * elapsed))
        m.zoomNow = m.zoom
        m:SetPortraitZoom(m.zoom)
    end
end

-- False from the client: it can't draw them (too far away).
local function crest(unit, drawn)
    local h, m = Model.holder, Model.model
    if not h.crest then return end
    local faction = drawn == false and UnitFactionGroup(unit) or nil
    if DUI.IsSecret(faction) then faction = nil end
    local file = faction and Model.CREST[faction]
    if file then h.crest:SetTexture(file) end
    h.crest:SetShown(file ~= nil)
    h.shadow:SetShown(file == nil)
    m:SetShown(file == nil)
end

-- Glow in their class color (the player's own accent wouldn't help here).
function Model.Paint(unit)
    local h = Model.holder
    if not h then return end
    local _, token = UnitClass(unit)
    if type(token) == "string" and not DUI.IsSecret(token) then
        local r, g, b = DUI.Style.ClassColor(token)
        h.glow:SetVertexColor(r, g, b, 1)
    else
        h.glow:SetVertexColor(DUI.Style.Accent())
    end
end

-- New player: the client dresses the model, then it fades in.
function Model.SetUnit(unit)
    Model.Paint(unit)
    local m = Model.model
    if not (m and unit) then return end
    m.facing, m.speed, m.dragX = 0, 0, nil
    m:SetAlpha(0)
    if DUI.IS_RETAIL then
        m.zoom, m.zoomNow = 0, 0
        Model.holder:SetScript("OnUpdate", DUI.Pad.On() and Model.Stick or nil)
        m:Show()   -- a hidden model answers nothing
        local ok, drawn = DUI.SafeReturn(m.SetUnit, m, unit)
        DUI.SafeCall(m.SetPortraitZoom, m, 0)
        crest(unit, not ok or drawn)
    else
        DUI.SafeCall(m.SetUnit, m, unit)
    end
    DUI.SafeCall(m.SetFacing, m, 0)
    DUI.Motion.Fade(m, 0, 1, DUI.Motion.NORMAL)
end

-- Same player, gear changed (late links, a swap): the client re-dresses it in place,
-- no fade since the model is already up.
function Model.Dress(unit)
    local m = Model.model
    if not (m and unit) then return end
    DUI.SafeCall(m.SetUnit, m, unit)
    DUI.SafeCall(m.SetFacing, m, m.facing or 0)
end

-- Retail: they shifted form or changed looks while shown.
function Model.Changed()
    local m = Model.model
    if m and m:IsShown() then DUI.SafeCall(m.RefreshUnit, m) end
end

function Model.Clear()
    local m = Model.model
    if m and type(m.ClearModel) == "function" then DUI.SafeCall(m.ClearModel, m) end
end
