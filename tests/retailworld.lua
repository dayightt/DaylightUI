-- A retail character for the fake game (stub.Load({ game = "retail" })): its class
-- and specs the way retail's C_SpecializationInfo answers. Use inside stub.Load's
-- `before`:
--   RW.Player({ class = "PALADIN", spec = 3 })
-- RW.SetSpec(n) swaps spec the way the client does, with its events.
local stub = require("stub")

local RW = {}

-- Class id and specs (id, name), from the game's ChrSpecialization data.
RW.CLASSES = {
    WARRIOR = { id = 1, specs = { { 71, "Arms" }, { 72, "Fury" }, { 73, "Protection" } } },
    PALADIN = { id = 2, specs = { { 65, "Holy" }, { 66, "Protection" }, { 70, "Retribution" } } },
    ROGUE = { id = 4, specs = { { 259, "Assassination" }, { 260, "Outlaw" }, { 261, "Subtlety" } } },
    DEATHKNIGHT = { id = 6, specs = { { 250, "Blood" }, { 251, "Frost" }, { 252, "Unholy" } } },
    DRUID = { id = 11, specs = { { 102, "Balance" }, { 103, "Feral" }, { 104, "Guardian" }, { 105, "Restoration" } } },
}

function RW.Player(opts)
    opts = opts or {}
    local class = opts.class or "PALADIN"
    local info = assert(RW.CLASSES[class], "retailworld: add " .. tostring(class) .. " to RW.CLASSES")
    RW.class, RW.info, RW.spec = class, info, opts.spec or 1
    stub.units.player = stub.units.player or {}
    local p = stub.units.player
    p.name, p.class, p.isPlayer, p.friend = opts.name or p.name or "Tester", class, true, true
    if opts.realm then stub.playerRealm = opts.realm end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        _G.C_SpecializationInfo, _G.GetSpecializationInfoForClassID = nil, nil
    end
    -- Retail has one talent group; the spec is an index into the class's specs.
    _G.GetNumSpecGroups = function() return 1 end
    _G.C_SpecializationInfo = {
        GetActiveSpecGroup = function() return 1 end,
        GetSpecialization = function() return RW.spec end,
        GetNumSpecializationsForClassID = function(classID)
            for _, c in pairs(RW.CLASSES) do if c.id == classID then return #c.specs end end
            return 0
        end,
        GetSpecializationInfo = function(index)
            local s = info.specs[index]
            if s then return s[1], s[2] end
        end,
    }
    _G.GetSpecializationInfoForClassID = function(classID, index)
        for _, c in pairs(RW.CLASSES) do
            if c.id == classID and c.specs[index] then return c.specs[index][1], c.specs[index][2] end
        end
    end
end

-- The client's order when a spec changes (SpecializationFrame, live): the unit
-- event, then the player-only one.
function RW.SetSpec(n)
    RW.spec = n
    stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    stub.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
end

return RW
