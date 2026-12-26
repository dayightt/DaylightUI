-- Your keystone goes into the font of power when its window opens (retail).
-- Only the key for the dungeon you're in, never in a fight, and starting the
-- run stays your click.

local _, ns = ...
local DUI = DaylightUI

local Keystone = {}
ns.Keystone = Keystone
ns.features[#ns.features + 1] = Keystone

Keystone.CHECK = 0.5   -- seconds before a key the font didn't take goes back in the bag

local mod, listening

local function wanted() return mod and mod.db and mod.db.autoKeystone == true end

-- The instance a key opens. The link names the key's dungeon.
local function mapOf(link)
    local M = C_MythicPlus
    local dungeon = type(link) == "string" and tonumber(link:match("keystone:%d+:(%d+)"))
        or M.GetOwnedKeystoneChallengeMapID()
    local map = dungeon and select(6, C_ChallengeMode.GetMapUIInfo(dungeon))
    return map or M.GetOwnedKeystoneMapID()
end

-- The bag, slot and item id of the key for the dungeon you're in.
local function find()
    local here = select(8, GetInstanceInfo())
    if not here then return nil end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and C_Item.IsItemKeystoneByID(id) == true
                and mapOf(C_Container.GetContainerItemLink(bag, slot)) == here then
                return bag, slot, id
            end
        end
    end
end

local function put()
    local f = ChallengesKeystoneFrame
    if not wanted() or InCombatLockdown() or not (f and f:IsShown()) then return end
    -- A key already in, or something in your hand: leave both alone.
    if C_ChallengeMode.HasSlottedKeystone() or CursorHasItem() then return end
    local bag, slot, id = find()
    if not bag then return end
    C_Container.PickupContainerItem(bag, slot)
    if not CursorHasItem() then return end
    C_ChallengeMode.SlotKeystone()
    C_Timer.After(Keystone.CHECK, function()
        if C_ChallengeMode.HasSlottedKeystone() then return end
        local kind, held = GetCursorInfo()
        if kind == "item" and held == id then ClearCursor() end
    end)
end

-- The game opens the window on this same event and empties the font as it shows,
-- so the key goes in a moment later.
local function onOpen()
    if not wanted() then return end
    C_Timer.After(0, function() DUI.AfterCombat(put, "qol:keystone") end)
end

local function apply()
    if listening or not DUI.IS_RETAIL or not wanted() then return end
    listening = true
    DUI.RegisterEvent("CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN", onOpen)
end

function Keystone.Enable(m)
    mod = m
    apply()
end

function Keystone.Refresh(m)
    mod = m
    apply()
end
