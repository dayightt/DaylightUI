-- The role buttons of retail's group finder: one per role with its art, a padlock when
-- what you picked doesn't take it, the bonus coin on its corner while it is in short
-- supply, and the tick to offer to lead. The page says what is true (state), this draws it.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Retail = DUI.Lfg.Retail
local Queue = Retail.Queue

local SIZE, GAP, ART, COIN = 58, 12, 26, 19
local BREATH = 0.8   -- seconds out, the same back in
local COINS = { "Interface\\Icons\\INV_Misc_Coin_17", "Interface\\Icons\\INV_Misc_Coin_18", "Interface\\Icons\\INV_Misc_Coin_19" }

local NAMES = {
    TANK = function() return TANK or L["Tank"] end,
    HEALER = function() return HEALER or L["Healer"] end,
    DAMAGER = function() return DAMAGER or L["Damage@@role"] end,
}
function Retail.RoleName(role) return NAMES[role]() end

local function tip(owner, draw)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    Tips.Clear()
    draw()
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end
local function untip(owner) if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end end

local function roleTip(r)
    if not r.can then
        Tips.Title(ERR_ROLE_UNAVAILABLE or L["Role unavailable"])
        Tips.Text(_G["ROLE_DESCRIPTION_" .. r.role] or "")
        Tips.Text(r.class and YOU_ARE_NOT_SPECIALIZED_IN_ROLE or YOUR_CLASS_MAY_NOT_PERFORM_ROLE, Style.INK.BAD)
        return
    end
    if r.locked then
        Tips.Title(ERR_ROLE_UNAVAILABLE or L["Role unavailable"])
    else
        Tips.Title(Retail.RoleName(r.role))
        Tips.Text(_G["ROLE_DESCRIPTION_" .. r.role] or "")
        if r.works < r.of then Tips.Text(INSTANCE_ROLE_WARNING_TEXT or "", Style.INK.WARN) end
    end
    for _, why in ipairs(r.why) do Tips.Text(why, Style.INK.BAD) end
end

local function coinTip(r)
    Tips.Title(string.format(LFG_CALL_TO_ARMS or "%s", Retail.RoleName(r.role)))
    Tips.Text(LFG_CALL_TO_ARMS_EXPLANATION or "")
end

local function makeRole(box, role, set)
    local b = W.Button(box, Retail.RoleName(role), SIZE)
    b:SetWidth(SIZE)
    b:SetMotionScriptsWhileDisabled(true)
    Style.SetTextSize(b.text, Style.SIZE.tiny)
    b.text:ClearAllPoints()
    b.text:SetPoint("BOTTOM", b, "BOTTOM", 0, 9)
    b.badge = W.Role(b, ART)
    b.badge:SetPoint("TOP", b, "TOP", 0, -8)
    b.lock = W.Icon(b, "ui-lock.png", 12, Style.INK.LABEL, "OVERLAY")
    b.lock:SetPoint("TOPRIGHT", b, "TOPRIGHT", -5, -5)
    b.lock:Hide()
    b.coin = CreateFrame("Button", nil, b)
    b.coin:SetSize(COIN, COIN)
    b.coin:SetPoint("TOPRIGHT", b, "TOPRIGHT", 5, 6)
    b.coin:SetFrameLevel(b:GetFrameLevel() + 5)
    b.coin.edge = b.coin:CreateTexture(nil, "ARTWORK")
    b.coin.edge:SetAllPoints(b.coin)
    b.coin.icon = b.coin:CreateTexture(nil, "OVERLAY")
    b.coin.icon:SetPoint("TOPLEFT", b.coin, "TOPLEFT", 1, -1)
    b.coin.icon:SetPoint("BOTTOMRIGHT", b.coin, "BOTTOMRIGHT", -1, 1)
    Style.CropIcon(b.coin.icon)
    -- A short role you could take breathes until you do: the client plays it, not Lua.
    b.coin.breath = b.coin:CreateAnimationGroup()
    b.coin.breath:SetLooping("BOUNCE")
    local a = b.coin.breath:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.45)
    a:SetDuration(BREATH)
    a:SetSmoothing("IN_OUT")
    b.coin:Hide()
    local function click()
        local r = b.state
        if r and not b.off then set(role, not r.on) end
    end
    b:SetScript("OnClick", click)
    b.coin:SetScript("OnClick", click)
    b:HookScript("OnEnter", function() if b.state then tip(b, function() roleTip(b.state) end) end end)
    b:HookScript("OnLeave", function() untip(b) end)
    b.coin:SetScript("OnEnter", function() tip(b.coin, function() coinTip(b.state) end) end)
    b.coin:SetScript("OnLeave", function() untip(b.coin) end)
    return b
end

local function fillRole(b, r, frozen)
    b.state = r
    local usable = r.can and not r.locked
    b.badge.Set(r.role, not (frozen and r.on or usable))
    b.SetOff(frozen or not usable)
    -- Off keeps its light while you're queued with it.
    b.active = r.on
    b.trace.To(r.on)
    W.ButtonInk(b, r.on and Style.INK.VALUE or Style.INK.TEXT)
    -- The padlock is orange for a role only some of your picks take.
    local some = r.can and not r.locked and r.works < r.of
    if some or r.can and r.locked then DUI.Palette.Paint(b.lock, "SetVertexColor", some and Style.INK.WARN or Style.INK.LABEL, 1) end
    W.EaseShown(b.lock, r.can and (r.locked or some))
    if r.coin then
        b.coin.icon:SetTexture(COINS[r.coin])
        b.coin.icon:SetDesaturated(frozen or not usable)
        Style.PaintAccent(b.coin.edge, usable and not frozen and 1 or 0.4)
    end
    b.coin:SetShown(r.coin ~= nil)
    local calls = r.coin ~= nil and r.pulse == true and not r.on and DUI.Motion.On()
    if calls ~= b.coin.breath:IsPlaying() then
        if calls then b.coin.breath:Play() else b.coin.breath:Stop() end
    end
end

local function makeLead(box)
    local b = CreateFrame("Button", nil, box)
    b:SetHeight(22)
    b:SetMotionScriptsWhileDisabled(true)
    b.tick = W.Tick(b)
    b.tick:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b.text:SetPoint("LEFT", b.tick, "RIGHT", 8, 0)
    b.text:SetText(L["I can lead the group"])
    b:SetScript("OnClick", function()
        if b.frozen then return end
        DUI.Sound.Play("toggle")
        Queue.SetRole("LEAD", not b.on)
    end)
    b:SetScript("OnEnter", function() tip(b, function()
        Tips.Title(LEADER or L["Leader"])
        Tips.Text(GUIDE_TOOLTIP or "")
    end) end)
    b:SetScript("OnLeave", function() untip(b) end)
    return b
end

-- spec.leader: with the lead tick. spec.only: just the roles your spec has. spec.set(role,
-- on): saves a tick (the dungeon queue's own by default). Returns the box: roles[role], lead, Fill(state).
Retail.ROLES_H = SIZE
function Retail.Roles(parent, spec)
    local box = CreateFrame("Frame", nil, parent)
    box.roles = {}
    for i, role in ipairs(Queue.ROLES) do
        local b = makeRole(box, role, spec and spec.set or Queue.SetRole)
        b:SetPoint("TOP", box, "TOP", (i - 2) * (SIZE + GAP), 0)
        box.roles[role] = b
    end
    box:SetHeight(SIZE)
    if spec and spec.leader then
        box.lead = makeLead(box)
        box.lead:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -SIZE - 8)
        box.lead:SetWidth(200)
        box:SetHeight(SIZE + 30)
    end
    function box.Fill(state)
        for role, b in pairs(box.roles) do fillRole(b, state[role], state.frozen) end
        if spec and spec.only then
            local mine = {}
            for _, role in ipairs(Queue.ROLES) do
                box.roles[role]:SetShown(state[role].can)
                if state[role].can then mine[#mine + 1] = box.roles[role] end
            end
            for i, b in ipairs(mine) do
                b:ClearAllPoints()
                b:SetPoint("TOP", box, "TOP", (i - (#mine + 1) / 2) * (SIZE + GAP), 0)
            end
        end
        if box.lead then
            box.lead.on = state.lead.on
            box.lead.tick.SetOn(state.lead.on)
            box.lead.frozen = state.frozen or not state.lead.can
            box.lead:SetEnabled(not box.lead.frozen)
            Style.InkText(box.lead.text, state.lead.can and "TEXT" or "OFF")
        end
    end
    return box
end
