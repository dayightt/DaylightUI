-- Auto repair at vendors that can repair, whichever vendor window is open. Uses
-- guild funds first when that option is on and the guild allows it.
local _, DUI = ...
DUI.Npc = DUI.Npc or {}
local ns = DUI.Npc
local L = DUI.L

local Repair = {}
ns.Repair = Repair

local function fn(name) return type(_G[name]) == "function" and _G[name] or nil end

Repair.CHECK = 0.5     -- seconds to wait before checking whether the guild actually paid

local open = false     -- at a vendor right now

-- These switches were the Bags module's once. A character that played without that
-- module then was never repaired for, so it isn't now either until its player
-- switches it on. The profile can't hold that: characters with Bags on share it.
function Repair.Settle()
    local c = DUI.DB.Character()
    if c.repairHere == nil then
        c.repairHere = not (DUI.DB.Active().repairWithBags and DUI:GetModule("Bags") == nil)
    end
end

function Repair.On()
    return DUI:Get("NPC", "autoRepair") == true and DUI.DB.Character().repairHere ~= false
end

function Repair.Switch(on)
    if on then DUI.DB.Character().repairHere = true end
    return DUI:Set("NPC", "autoRepair", on == true)
end

local function cost()
    local c, can = GetRepairAllCost()
    if not can or type(c) ~= "number" then return 0 end
    return c
end

-- Repairs everything with the player's own gold, or reports being short.
local function ownMoney(c)
    if GetMoney() >= c then
        RepairAllItems()
        DUI.Print(string.format(L["Repaired for %s."], DUI.MoneyString(c)))
    else
        DUI.Print(string.format(L["Not enough money to repair (costs %s)."], DUI.MoneyString(c)))
    end
end

function Repair.OnVendor()
    if not Repair.On() then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if not (fn("CanMerchantRepair") and fn("GetRepairAllCost") and fn("RepairAllItems")) then return end
    if not CanMerchantRepair() then return end
    local c = cost()
    if c <= 0 then return end

    local guild = false
    if DUI:Get("NPC", "repairGuild") == true and fn("CanGuildBankRepair") and CanGuildBankRepair() then
        local allowed = fn("GetGuildBankWithdrawMoney") and GetGuildBankWithdrawMoney()
        guild = allowed == -1 or (type(allowed) == "number" and allowed >= c)
    end
    if not guild then return ownMoney(c) end
    -- The guild bank can be short even within the allowance and the game doesn't
    -- say so. Check again a moment later and fall back to own gold if nothing got
    -- repaired.
    RepairAllItems(true)
    C_Timer.After(Repair.CHECK, function()
        local left = cost()
        if left <= 0 then
            DUI.Print(string.format(L["Repaired for %s (guild)."], DUI.MoneyString(c)))
        elseif open and CanMerchantRepair() then
            ownMoney(left)
        end
    end)
end

function Repair.Enable()
    Repair.Settle()
    DUI.RegisterEvent("MERCHANT_SHOW", function() open = true; Repair.OnVendor() end)
    DUI.RegisterEvent("MERCHANT_CLOSED", function() open = false end)
end
