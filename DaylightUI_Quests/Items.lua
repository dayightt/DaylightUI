-- Quest item buttons. Custom secure buttons (the game's would call a protected
-- function from tainted code) in a column beside the list, each lined up with its
-- quest's title. Being secure, they're only created, moved, shown and hidden out
-- of combat. They're parented to a holder on UIParent and placed in screen
-- coordinates, never anchored to the list (no anchors between protected frames and addon frames).
-- In combat the tracker holds any layout that would move them; cooldowns, range
-- and alpha still update.

local _, ns = ...
local DUI = DaylightUI
local secret = DUI.IsSecret
local Style = DUI.Style

local Items = {}
ns.Items = Items

Items.SIZE = 24
Items.GAP = 10              -- between a button and the list
Items.RANGE_TICK = 0.2
Items.OUT_OF_RANGE = { 1, 0.35, 0.35 }
Items.WAITING = { 0.4, 0.4, 0.4 }  -- a cooldown that can't run yet, the game's own dim
DUI.Palette.Role("quests.waiting", Items.WAITING)   -- a theme can replace it (Palette.lua)
-- Walking into the quest's area runs a light round the button (the game pulses
-- its button six times there): AREA_LAPS rounds of AREA_LAP seconds.
Items.AREA_LAP = 1
Items.AREA_LAPS = 6
Items.AREA_LIGHT = Items.AREA_LAP * Items.AREA_LAPS
Items.PLATES = 40           -- nameplate units checked for who you are fighting
Items.FORGET = 5            -- seconds a used-on name is kept when no fight follows

local buttons, want = {}, {}
Items.buttons = buttons

local holder = CreateFrame("Frame", "DaylightUIQuestItems", UIParent)
holder:SetAllPoints(UIParent)
holder:SetFrameStrata("LOW")
holder:EnableMouse(false)
Items.holder = holder

local NONE = {}

-- What a button was last given, so the same values aren't set again: position
-- (side, x, y, alpha, plain numbers computed from the addon's own frames),
-- cooldown and range tint. Cleared whenever anything else moves, shows, hides or
-- fades it.
local function forget(btn)
    btn.atSide, btn.atX, btn.atY, btn.atA = nil, nil, nil, nil
    btn.cdStart, btn.cdDur, btn.tint = nil, nil, nil
end

local function make(id)
    local b = CreateFrame("Button", "DaylightUIQuestItem" .. id, holder, "SecureActionButtonTemplate")
    b:SetSize(Items.SIZE, Items.SIZE)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    Style.CropIcon(b.icon)
    -- The icon sits inside the border like on action buttons, otherwise it covers
    -- the shell and the button looks like a bare game icon.
    Style.Shell(b, { borderPx = 2, noBevel = true })
    local T = DUI.Pixel.Px(b, 2)
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", T, -T)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -T, T)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    b.count = Style.Text(b, Style.SIZE.tiny, "RIGHT")
    b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    -- Made here, out of combat, so a fight never has to add regions to a secure button.
    b.areaRun = DUI.Motion.EdgeRun(b, { size = 10, lap = Items.AREA_LAP })
    -- The game's link click (CHATLINK) has no secure action (Items.Place), so with a
    -- chat box open it links the item instead of using it. Only the release acts:
    -- the button takes both halves of a click.
    b:SetScript("PostClick", function(self, _, down)
        if down or self.spell or not (IsModifiedClick and IsModifiedClick("CHATLINK")) then return end
        if not DUI.InsertLink(self.link) then
            DUI.ShowError(ns.Clicks.LINK_NO_CHAT)
        end
    end)
    b:SetScript("OnEnter", DUI.Win.Parts.ItemTip(function(self)
        if GameTooltip and self.spell then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetSpellByID(self.spell)
            GameTooltip:Show()
        elseif GameTooltip and self.link then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetHyperlink(self.link)
            GameTooltip:Show()
        end
    end, nil, true))   -- live: the item's cooldown counts down in its tooltip
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end

-- Some quest items put you in combat with what they're used on (the salve on a
-- sickly gazelle), and an "In combat" fade would then hide the tracker being used.
-- The name of what a quest item was last used on keeps it shown while everything
-- fighting you has that name. A fight with anything else fades it as usual.
local usedOn = nil
local usedOnBy = nil   -- which use set it, so an older use's timer leaves a newer one alone

-- type() first: comparing a secret value, even with nil, is an error.
local function plain(v) return type(v) ~= "nil" and not secret(v) end

local function itemSpell(link)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if not (id and C_Item and C_Item.GetItemSpell) then return nil end
    local ok, _, spell = pcall(C_Item.GetItemSpell, id)
    return ok and plain(spell) and spell or nil
end

-- A unit in a fight with you: in combat, with you on its threat list.
local function foe(unit)
    if UnitExists(unit) ~= true then return false end
    local ok, fighting = pcall(UnitAffectingCombat, unit)
    if not (ok and plain(fighting) and fighting == true) then return false end
    local Threat = DUI.Threat
    return Threat ~= nil and Threat.Level("player", unit) ~= nil
end

-- nil: not fighting you. Otherwise whether its name is the one the item was used on
-- (a name that can't be read counts as another).
local function sameFoe(unit)
    if not foe(unit) then return nil end
    local ok, name = pcall(UnitName, unit)
    return ok and plain(name) and name == usedOn
end

function Items.Awake()
    -- Fade.fighting: PLAYER_REGEN_DISABLED, where the fade checks first, comes before the lockdown.
    if not usedOn or not (InCombatLockdown() or (DUI.Fade and DUI.Fade.fighting)) then return false end
    local seen = false
    local same = sameFoe("target")
    if same == false then return false end
    seen = seen or same == true
    for i = 1, Items.PLATES do
        same = sameFoe("nameplate" .. i)
        if same == false then return false end
        seen = seen or same == true
    end
    return seen
end

DUI.RegisterEvent("UNIT_SPELLCAST_SENT", function(_, unit, target, _, spellID)
    if not (plain(unit) and unit == "player" and plain(spellID)) then return end
    for id in pairs(want) do
        local btn = buttons[id]
        if btn and itemSpell(btn.link) == spellID then
            if plain(target) and type(target) == "string" and target ~= "" then
                usedOn = target
                -- No fight within a few seconds: forget it, so a later fight with
                -- something of the same name fades as usual.
                local mine = {}
                usedOnBy = mine
                C_Timer.After(Items.FORGET, function()
                    if usedOnBy ~= mine then return end
                    if InCombatLockdown() or (DUI.Fade and DUI.Fade.fighting) then return end
                    usedOn, usedOnBy = nil, nil
                end)
            end
            return
        end
    end
end)
DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function() usedOn, usedOnBy = nil, nil end)

function Items.Any()
    for id in pairs(want) do if buttons[id] and buttons[id]:IsShown() then return true end end
    return false
end
-- The info panel moves the tracker's anchor in a fight only while no button
-- shows: these can't follow the list until the fight ends.
DUI.QuestItemsShown = Items.Any

-- The list's view, used to line buttons up and to tell what's scrolled out of sight.
local function view() return ns.Tracker and ns.Tracker.view end

-- top, vt, vb: the block's top and the view's top and bottom, if the caller
-- already has them.
function Items.InView(f, top, vt, vb)
    if top == nil then
        local v = view()
        top, vt, vb = f:GetTop(), v and v:GetTop(), v and v:GetBottom()
    end
    if type(top) ~= "number" or type(vt) ~= "number" or type(vb) ~= "number" then return true end
    -- The button sits by the title, so it leaves once the title slides under the
    -- pinned header (the rest of the quest stays in view).
    local S = ns.Scroll
    if S and S.offset > 0 then vt = vt - S.topInset end
    return top <= vt + 1 and top - Items.SIZE >= vb - 1
end

function Items.Sync(blocks, frames)
    Items.blocks, Items.frames = blocks, frames
    if ns.Tracker and ns.Tracker.starting then Items.Place(); return end
    DUI.AfterCombat(Items.Place, "quests:items")
end

function Items.Place()
    for k in pairs(want) do want[k] = nil end
    for _, b in ipairs(Items.blocks or {}) do
        local q = b.kind == "quest" and b.quest
        if q and q.item then
            want[q.id] = true
            local btn = buttons[q.id] or make(q.id)
            buttons[q.id] = btn
            local itemID = q.item.link:match("item:(%d+)")
            local fresh = btn.questID ~= q.id
            btn.link, btn.logIndex, btn.questID = q.item.link, q.logIndex, q.id
            btn:SetAttribute("type", "item")
            btn:SetAttribute("item", itemID and ("item:" .. itemID) or q.item.link)
            -- The link keys get no action (ATTRIBUTE_NOOP): a secure button can't ask
            -- in a fight whether a chat box is open, so they always link.
            local link = DUI.Win.ClickPrefix("CHATLINK")
            if btn.linkKey ~= link then
                if btn.linkKey then btn:SetAttribute(btn.linkKey .. "type*", nil) end
                if link then btn:SetAttribute(link .. "type*", "") end
                btn.linkKey = link
            end
            btn.blockKey = b.key
            if fresh then Items.CheckArea(btn) end
            btn.icon:SetTexture(q.item.icon)
            local charges = q.item.charges
            btn.count:SetText((type(charges) == "number" and not secret(charges) and charges > 1) and charges or "")
            btn:SetAlpha(1)
            forget(btn)
        elseif b.cast then
            -- A spell a scenario stage gives you (retail).
            local c = b.cast
            want[c.id] = true
            local btn = buttons[c.id] or make(c.id)
            buttons[c.id] = btn
            btn.spell, btn.blockKey = c.spell, b.key
            btn:SetAttribute("type", "spell")
            btn:SetAttribute("spell", c.spell)
            btn.icon:SetTexture(c.icon)
            btn:SetAlpha(1)
            forget(btn)
        end
    end
    for id, btn in pairs(buttons) do
        if not want[id] then
            btn:Hide()
            forget(btn)
        end
    end
    Items.Follow()
    Items.Refresh()
    Items.Tick()
end

-- Lines each button up with its quest as the list moves (out of combat). Runs
-- every frame something in the list moves, so buttons already in place are
-- left alone.
function Items.Follow()
    if not next(want) or ns.Locked() then return end
    local v = view()
    local frames = Items.frames or NONE
    local side = DUI:GetModule("Quests").db.itemSide
    local left, right = v and v:GetLeft(), v and v:GetRight()
    local vt, vb = v and v:GetTop(), v and v:GetBottom()
    local ui = UIParent:GetEffectiveScale()
    for id in pairs(want) do
        local btn, f = buttons[id], frames[buttons[id] and buttons[id].blockKey]
        local top = f and f:GetTop()
        if btn and f and f:IsShown() and type(top) == "number" and type(left) == "number" and Items.InView(f, top, vt, vb) then
            local s = f:GetEffectiveScale() / ui
            local onRight = side == "right" and type(right) == "number"
            local x = onRight and (right * s + Items.GAP) or (left * s - Items.GAP)
            local y = top * s + 1
            local a = f:GetAlpha()
            if secret(a) then a = nil end
            if not (btn.atSide == onRight and btn.atX == x and btn.atY == y and a ~= nil and btn.atA == a and btn:IsShown()
                and btn.atS == s) then
                -- Same scale as the list next to it (master scale times the tracker's own), with
                -- offsets in its own scale.
                if btn.atS ~= s then btn:SetScale(s) end
                btn:ClearAllPoints()
                btn:SetPoint(onRight and "TOPLEFT" or "TOPRIGHT", UIParent, "BOTTOMLEFT", x / s, y / s)
                btn:SetAlpha(a or f:GetAlpha())
                btn:Show()
                btn.atSide, btn.atX, btn.atY, btn.atA, btn.atS = onRight, x, y, a, s
            end
        elseif btn and not (f and type(top) ~= "number") then
            btn:Hide()
            forget(btn)
        elseif btn then
            btn:Show()      -- the test stub (and a frame not laid out yet) has no positions: show it, place it next time
            forget(btn)
        end
    end
end

-- The list moved without a relayout (dragged in unlock mode, reset, the panel above
-- resized, UI scale changed). The buttons follow, after combat if in one.
local lastLeft, lastTop
function Items.FollowIfMoved()
    local v = view()
    local left, top = v and v:GetLeft(), v and v:GetTop()
    if type(left) ~= "number" or type(top) ~= "number" then return end
    if left == lastLeft and top == lastTop then return end
    if InCombatLockdown() then return end
    lastLeft, lastTop = left, top
    Items.Follow()
end

-- A shown button under the mouse (it wakes the tracker's fade).
function Items.Hovered()
    for id in pairs(want) do
        local btn = buttons[id]
        if btn and btn:IsShown() and btn:IsMouseOver() == true then return true end
    end
    return false
end

-- Cooldowns and range are allowed in combat since they don't change the secure
-- button. Each is only set when it changed (checked every 0.2 s).
function Items.Refresh()
    if not next(want) then return end
    for id, btn in pairs(buttons) do
        if want[id] and btn.spell then
            local cd = C_Spell and C_Spell.GetSpellCooldownDuration
            local d = type(cd) == "function" and cd(btn.spell)
            if type(d) ~= "nil" and btn.cooldown.SetCooldownFromDurationObject then
                btn.cooldown:SetCooldownFromDurationObject(d, true)
            end
        elseif want[id] and btn.logIndex then
            local start, dur, enable = nil, nil, nil
            if type(GetQuestLogSpecialItemCooldown) == "function" then start, dur, enable = GetQuestLogSpecialItemCooldown(btn.logIndex) end
            if secret(start) or secret(dur) then
                -- SetCooldown refuses secrets from addon code (AllowedWhenUntainted in the
                -- game's API docs), and these items have no duration object, so the sweep is
                -- left as it was.
            elseif type(start) == "number" and type(dur) == "number" and dur > 0 then
                if btn.cdStart ~= start or btn.cdDur ~= dur then
                    btn.cooldown:SetCooldown(start, dur)
                    btn.cdStart, btn.cdDur = start, dur
                end
            elseif btn.cdStart ~= false then
                btn.cooldown:Clear()
                btn.cdStart, btn.cdDur = false, false
            end
            local inRange = type(IsQuestLogSpecialItemInRange) == "function" and IsQuestLogSpecialItemInRange(btn.logIndex)
            -- A cooldown that can't run yet (enable 0, the game's dim) wins over range.
            local waiting = not (secret(dur) or secret(enable)) and type(dur) == "number" and dur > 0 and enable == 0
            local tint = (waiting and "wait") or ((not secret(inRange) and inRange == 0) and "out") or false
            if btn.tint ~= tint then
                btn.tint = tint
                local c = (tint == "wait" and Items.WAITING) or (tint == "out" and Items.OUT_OF_RANGE) or nil
                if c then DUI.Palette.Paint(btn.icon, "SetVertexColor", c, 1) else btn.icon:SetVertexColor(1, 1, 1) end
            end
        end
    end
end

-- The 0.2 s cooldown and range check only runs while a button is showing.
local function refreshTick() DUI.SafeCall(Items.Refresh) end
function Items.Tick()
    local any = next(want) ~= nil
    if any and not Items.ticker then
        Items.ticker = C_Timer.NewTicker(Items.RANGE_TICK, refreshTick)
    elseif not any and Items.ticker then
        Items.ticker:Cancel()
        Items.ticker = nil
    end
end

-- In combat, a button whose quest no longer has its item goes transparent (it
-- can't be hidden until combat ends).
function Items.Dim(snap)
    local has = {}
    for _, g in ipairs(snap.groups) do
        for _, q in ipairs(g.quests) do if q.item then has[q.id] = true end end
    end
    for _, s in ipairs(snap.sections or {}) do
        for _, q in ipairs(s.quests or {}) do if q.item then has[q.id] = true end end
    end
    for _, c in ipairs(snap.scenario and snap.scenario.casts or {}) do has[c.id] = true end
    for id, btn in pairs(buttons) do
        if want[id] and not has[id] then
            btn:SetAlpha(0)
            forget(btn)
        end
    end
end

DUI.RegisterEvent("BAG_UPDATE_COOLDOWN", function() Items.Refresh() end)

-- The quest's area on the map: the button's light runs its laps, then stops (it
-- doesn't wait for leaving, as the game's pulse doesn't). Each start has its own
-- token so an older timer leaves a newer light alone.
function Items.LightArea(btn)
    local run = btn and btn.areaRun
    if not run then return end
    run.Set(true, { DUI.Style.Accent() })
    local mine = {}
    run.token = mine
    C_Timer.After(Items.AREA_LIGHT, function()
        if run.token == mine then run.Set(false); run.token = nil end
    end)
end

-- Already inside when a button is given its quest (the game checks on set-up).
function Items.CheckArea(btn)
    local inside = C_Minimap and C_Minimap.IsInsideQuestBlob
    if type(inside) ~= "function" or type(btn.questID) ~= "number" then return end
    if inside(btn.questID) == true then Items.LightArea(btn) end
end

DUI.RegisterEvent("PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED", function(_, questID, inside)
    if inside ~= true or type(questID) ~= "number" or secret(questID) then return end
    if want[questID] then Items.LightArea(buttons[questID]) end
end)
