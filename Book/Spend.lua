-- Spending talent points through the same C_Traits calls the game's talent
-- frame uses (Blizzard_SharedTalentFrame.lua, Blizzard_ClassTalentsFrame.lua).
-- Click stages a rank with PurchaseRank. Right-click refunds a staged rank,
-- and Shift also clears dependents, like ClassTalentUtil.ShouldRefundClearEdges.
-- Undo calls RollbackConfig. Apply calls C_ClassTalents.CommitConfig(nil).
--
-- All permission checks come from the game, never from tier math done here:
-- canPurchaseRank / canRefundRank, GetNodeCost against the tree's currency,
-- whether the shown set is the active one, whether a commit is pending, and
-- CanChangeTalents for Apply (its error explains a disabled Apply button).

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book

local Spend = {}
ns.Spend = Spend

Spend.COMMIT_WAIT = 10   -- like the game's maximumCommitTime: no answer by then counts as failed
Spend.SWITCH_WAIT = 8    -- after this, an unfinished set switch is forgotten (no chime later)

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

local function traits() return type(C_Traits) == "table" and C_Traits or nil end

-- The talent set on screen and its config.
function Spend.Group() return (ns.Talents and ns.Talents.group) or ns.TalentData.ActiveGroup() end
function Spend.Config() return ns.TalentData.ConfigID(Spend.Group()) end

-- True when the shown set isn't the active one, or an Apply is pending.
function Spend.Locked()
    if Spend.committing then return true end
    return Spend.Group() ~= ns.TalentData.ActiveGroup()
end

-- Same check as the game's CanAfford.
function Spend.Afford(node, data)
    local C = traits()
    local configID = data and data.configID or Spend.Config()
    local costs = C and configID and call(C.GetNodeCost, configID, node.id)
    if type(costs) ~= "table" then return true end
    local have = data and data.currency or {}
    for _, cost in ipairs(costs) do
        if type(cost) == "table" and type(cost.amount) == "number" and (have[cost.ID] or 0) < cost.amount then return false end
    end
    return true
end

function Spend.CanBuy(node, data)
    return node ~= nil and not Spend.Locked() and node.canBuy and Spend.Afford(node, data) or false
end

function Spend.CanRefund(node)
    return node ~= nil and not Spend.Locked() and node.canRefund or false
end

-- Buy and Refund return true when the game accepted the change.
function Spend.Buy(node, data)
    if not Spend.CanBuy(node, data) then return false end
    local C, configID = traits(), Spend.Config()
    return call(C.PurchaseRank, configID, node.id) == true
end

function Spend.Refund(node)
    if not Spend.CanRefund(node) then return false end
    local C, configID = traits(), Spend.Config()
    local clear = type(IsShiftKeyDown) == "function" and IsShiftKeyDown() and true or false
    return call(C.RefundRank, configID, node.id, clear) == true
end

-- Whether the shown set has staged points, like the game's HasAnyConfigChanges.
function Spend.HasChanges()
    if Spend.committing then return false end
    local C, configID = traits(), Spend.Config()
    return C and configID and call(C.ConfigHasStagedChanges, configID) == true or false
end

function Spend.Undo()
    if Spend.Locked() or not Spend.HasChanges() then return false end
    return call(traits().RollbackConfig, Spend.Config()) == true
end

-- Returns ok and, when not ok, the game's own error text if it gave one.
function Spend.CanApply()
    if Spend.Locked() or not Spend.HasChanges() then return false end
    local CT = C_ClassTalents
    if type(CT) ~= "table" or type(CT.CanChangeTalents) ~= "function" then return true end
    local canChange, canAdd, err = call(CT.CanChangeTalents)
    if canChange or canAdd then return true end
    return false, type(err) == "string" and err ~= "" and err or nil
end

-- staged is kept so the page can highlight those talents once the server confirms.
function Spend.Apply(staged)
    if not Spend.CanApply() then return false end
    -- Set this before the call, as TalentFrameBaseMixin:CommitConfig does:
    -- the answer can arrive while CommitConfig is still running.
    Spend.committing = Spend.Config()
    Spend.sent = staged or {}
    local token = {}
    Spend.token = token
    if call(C_ClassTalents.CommitConfig, nil) ~= true then
        if Spend.token == token then Spend.committing, Spend.sent, Spend.token = nil, nil, nil end
        return false
    end
    -- The game's talent window sounds its commit as it sends (commitSound).
    if DUI.Sound then DUI.Sound.Kit("UI_CLASS_TALENT_APPLY_CHANGES", "confirms") end
    if Spend.token ~= token then return true end   -- already answered
    C_Timer.After(Spend.COMMIT_WAIT, function()
        if Spend.token == token then Spend.Finished(false) end
    end)
    if ns.Talents then ns.Talents.Soon() end
    return true
end

-- Called from TRAIT_CONFIG_UPDATED, CONFIG_COMMIT_FAILED or the timeout.
function Spend.Finished(ok)
    if not Spend.committing then return end
    local sent = Spend.sent
    Spend.committing, Spend.sent, Spend.token = nil, nil, nil
    -- With the game's sounds picked, the game's own "applied" sound.
    if ok and DUI.Sound then DUI.Sound.Play("apply", "UI_CLASS_TALENT_APPLY_COMPLETE") end
    if ns.Talents then ns.Talents.Applied(ok and sent or nil) end
end

-- A switch unteaches one set's talent spells and teaches the other's again, and
-- the client takes each as a new spell: with its push-to-action-bar setting on,
-- it drops one into the first empty button of the bars still showing (the set
-- being left), and that lands on the new set's own bars, over a macro or an
-- empty button. So the push is held off while a switch casts and comes in, and
-- the player's own value goes back after. It is kept in saved data until then,
-- so a reload or disconnect mid-switch still puts it back at the next login.
Spend.PUSH_CVAR = "AutoPushSpellToActionBar"
Spend.PUSH_HOLD = 5   -- seconds after the switch for its spells to come in

local pushRun = 0

function Spend.ReleasePush()
    local root = DUI.DB.Root()
    local was = root.pushWas
    if was == nil then return end
    root.pushWas = nil
    if type(C_CVar) == "table" then DUI.SafeCall(C_CVar.SetCVar, Spend.PUSH_CVAR, was) end
end

-- Held for one switch: back after it lands (Spend.PushLanded), or after
-- SWITCH_WAIT when the cast was cut short and nothing came.
function Spend.HoldPush()
    local root = DUI.DB.Root()
    if root.pushWas == nil then
        if type(C_CVar) ~= "table" then return end
        local now = call(C_CVar.GetCVar, Spend.PUSH_CVAR)
        if type(now) ~= "string" or now == "0" then return end   -- off already, or no such setting
        root.pushWas = now
        DUI.SafeCall(C_CVar.SetCVar, Spend.PUSH_CVAR, "0")
    end
    pushRun = pushRun + 1
end

-- Started once the game took the switch.
function Spend.PushFallback()
    if DUI.DB.Root().pushWas == nil then return end
    local run = pushRun
    C_Timer.After(Spend.SWITCH_WAIT, function()
        if run == pushRun then Spend.ReleasePush() end
    end)
end

function Spend.PushLanded()
    if DUI.DB.Root().pushWas == nil then return end
    pushRun = pushRun + 1
    local run = pushRun
    C_Timer.After(Spend.PUSH_HOLD, function()
        if run == pushRun then Spend.ReleasePush() end
    end)
end

DUI.RegisterEvent("PLAYER_LOGIN", function() Spend.ReleasePush() end)
DUI.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", function() Spend.PushLanded() end)
DUI.RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED", function() Spend.PushLanded() end)

-- Switch talent sets, like the game's Activate button. This starts a cast.
function Spend.Activate(group)
    local S = C_SpecializationInfo
    if type(S) ~= "table" or group == ns.TalentData.ActiveGroup() then return false end
    if InCombatLockdown() then return false end
    if type(S.SetActiveSpecGroup) ~= "function" then return false end
    Spend.HoldPush()
    -- Through SafeCall, so a refusal reaches the error log instead of the click
    -- silently doing nothing; Activate then stays ready to try again.
    if not DUI.SafeCall(S.SetActiveSpecGroup, group) then Spend.ReleasePush(); return false end
    Spend.activating = group
    Spend.PushFallback()
    -- Moving interrupts the cast without any event, hence the timeout.
    C_Timer.After(Spend.SWITCH_WAIT, function()
        if Spend.activating == group then
            Spend.activating = nil
            if ns.Talents then ns.Talents.Soon() end
        end
    end)
    return true
end

function Spend.Init()
    if Spend.ready then return end
    Spend.ready = true
    DUI.RegisterEvent("TRAIT_CONFIG_UPDATED", function(_, configID)
        -- The event may carry this config or the active config ID (the game's
        -- frame watches the latter). Any other ID counts once nothing is staged.
        local mine = Spend.committing
        if not mine then return end
        if configID == mine or configID == call(C_ClassTalents.GetActiveConfigID)
            or (traits() and call(traits().ConfigHasStagedChanges, mine) == false) then
            Spend.Finished(true)
        end
    end)
    DUI.RegisterEvent("CONFIG_COMMIT_FAILED", function() Spend.Finished(false) end)
    DUI.RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED", function()
        if Spend.activating and DUI.Sound then DUI.Sound.Play("apply") end
        Spend.activating = nil
    end)
end

