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
    if DUI.IS_RETAIL then
        local can, why
        if type(C_ClassTalents) == "table" then can, why = call(C_ClassTalents.CanEditTalents) end
        return can == false, can == false and type(why) == "string" and why ~= "" and why or nil
    end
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

-- Retail's choice talents: a pick can be made once the talent could be learned,
-- and changed for free after that.
function Spend.CanChoose(node, data)
    return node ~= nil and not Spend.Locked() and not node.broken and (node.chosen or (node.canBuy and Spend.Afford(node, data))) or false
end

function Spend.Choose(node, entryID)
    local L = ns.Loadouts
    if L and L.Strays(node.id, entryID) then
        L.AskLeave(function() Spend.Choose(node, entryID) end)
        return "asked"
    end
    local C = traits()
    local clear = type(IsShiftKeyDown) == "function" and IsShiftKeyDown() and true or false
    return C ~= nil and call(C.SetSelection, Spend.Config(), node.id, entryID, clear) == true
end

function Spend.CanBuy(node, data)
    if node and node.pickOf then return node.rank < 1 and Spend.CanChoose(node.pickOf, data) end
    if node and node.picks then return Spend.CanChoose(node, data) end
    return node ~= nil and not Spend.Locked() and node.canBuy and Spend.Afford(node, data) or false
end

function Spend.CanRefund(node)
    if node and node.pickOf then return node.rank > 0 and Spend.CanRefund(node.pickOf) end
    return node ~= nil and not Spend.Locked() and node.canRefund or false
end

-- Buy and Refund return true when the game accepted the change.
function Spend.Buy(node, data)
    if not Spend.CanBuy(node, data) then return false end
    if node.pickOf then return Spend.Choose(node.pickOf, node.entryID) end
    local Lo = ns.Loadouts
    if DUI.IS_RETAIL and Lo.Strays(node.id) then
        Lo.AskLeave(function() Spend.Buy(node, ns.Talents.data) end)
        return "asked"
    end
    local C, configID = traits(), Spend.Config()
    return call(C.PurchaseRank, configID, node.id) == true
end

function Spend.Refund(node)
    if not Spend.CanRefund(node) then return false end
    if node.pickOf then node = node.pickOf end
    if node.picks then return Spend.Choose(node, nil) end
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
    if DUI.IS_RETAIL then ns.Loadouts.Undone() end
    return call(traits().RollbackConfig, Spend.Config()) == true
end

-- Retail: take back every class or spec point (or both). The hero tree stays,
-- as with the game's own Reset. It waits for Apply like any other change.
function Spend.CanReset()
    local data = ns.Talents and ns.Talents.data
    if not (data and data.classCurrency) or Spend.Locked() then return false end
    for _, t in ipairs(data.trees) do
        if t.kind ~= "hero" then
            for _, node in ipairs(t.nodes) do if (node.bought or 0) > 0 then return true end end
        end
    end
    return false
end

function Spend.Reset(which)
    if not Spend.CanReset() then return false end
    local data, C, ok = ns.Talents.data, traits(), false
    for _, kind in ipairs({ "class", "spec" }) do
        if which == kind or which == "all" then
            ok = call(C.ResetTreeByCurrency, data.configID, data.treeID, data[kind .. "Currency"]) == true or ok
        end
    end
    return ok
end

-- A learned talent on the page whose own requirement was taken back.
function Spend.Broken()
    for _, node in pairs(ns.Talents and ns.Talents.data and ns.Talents.data.byID or {}) do
        if node.broken and (not node.sub or node.tree == ns.Talents.data.hero) then return true end
    end
    return false
end

-- Returns ok and, when not ok, the game's own error text if it gave one.
function Spend.CanApply()
    if Spend.Locked() or not Spend.HasChanges() then return false end
    if DUI.IS_RETAIL and Spend.Broken() then return false, TALENT_FRAME_REFUND_INVALID_ERROR or DUI.L["Some learned talents lost what they need: take them back or relearn it."] end
    local CT = C_ClassTalents
    if type(CT) ~= "table" or type(CT.CanChangeTalents) ~= "function" then return true end
    local canChange, canAdd, err = call(CT.CanChangeTalents)
    if canChange or canAdd then return true end
    return false, type(err) == "string" and err ~= "" and err or nil
end

-- From here until the answer nothing can be changed.
local function wait(staged, loadout)
    Spend.committing = Spend.Config()
    Spend.sent, Spend.loadout = staged or {}, loadout
    Spend.token = {}
    return Spend.token
end

local function overdue(token)
    if Spend.token ~= token then return end   -- already answered
    C_Timer.After(Spend.COMMIT_WAIT, function()
        if Spend.token == token then Spend.Finished(false) end
    end)
    if ns.Talents then ns.Talents.Soon() end
end

-- staged is kept so the page can highlight those talents once the server confirms.
function Spend.Apply(staged)
    if not Spend.CanApply() then return false end
    local loadout = DUI.IS_RETAIL and ns.Loadouts.Selected() or nil
    -- Set this before the call, as TalentFrameBaseMixin:CommitConfig does:
    -- the answer can arrive while CommitConfig is still running.
    local token = wait(staged, loadout)
    if call(C_ClassTalents.CommitConfig, loadout) ~= true then
        if Spend.token == token then Spend.committing, Spend.sent, Spend.token = nil, nil, nil end
        return false
    end
    -- The game's talent window sounds its commit as it sends (commitSound).
    if DUI.Sound then DUI.Sound.Kit("UI_CLASS_TALENT_APPLY_CHANGES", "confirms") end
    overdue(token)
    return true
end

-- Retail: a loadout the game started learning by itself.
function Spend.Begin(staged, loadout)
    if DUI.Sound then DUI.Sound.Kit("UI_CLASS_TALENT_APPLY_CHANGES", "confirms") end
    overdue(wait(staged, loadout))
end

-- Called from TRAIT_CONFIG_UPDATED, CONFIG_COMMIT_FAILED or the timeout.
function Spend.Finished(ok)
    if not Spend.committing then return end
    local sent = Spend.sent
    Spend.committing, Spend.sent, Spend.token = nil, nil, nil
    if DUI.IS_RETAIL then ns.Loadouts.Committed(ok, Spend.loadout) end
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

