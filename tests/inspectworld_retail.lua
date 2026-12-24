-- The fake game's inspect on retail: inspectworld.lua's window over the retail talent
-- tree (talentworld.lua), plus what only retail answers for someone inspected: their
-- spec, PvP talents, loadout code and whole look (12.1.7, Blizzard_InspectUI/Mainline).
-- RI.world(spec) is stub.Load's `before`. spec: inspectworld's, plus race, spec (id),
-- pvp = { talent ids }, code, look (a list), drawn = false (too far to draw).
local stub = require("stub")
local IW = require("inspectworld")
local TW = require("talentworld")
local CR = require("charworld_retail")

local RI = {}

RI.PVP = { [5434] = { name = "Bitter Chill", icon = 135833 }, [5510] = { name = "Rot and Wither", icon = 136133 },
    [5429] = { name = "Strangulate", icon = 136214 } }

function RI.world(spec)
    spec = spec or {}
    return function()
        IW.world(spec)()
        TW.world(spec.talents or {})()
        RI.state = { dressed = {}, zoom = {}, asked = {} }
        Constants.TraitConsts = Constants.TraitConsts or {}
        Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID = TW.CONFIG
        local S = C_SpecializationInfo
        S.GetInspectSpecialization = function(unit) return unit == "target" and (spec.spec or 251) or 0 end
        S.GetInspectSelectedPvpTalent = function(_, i) return (spec.pvp or {})[i] end
        local info = S.GetPvpTalentInfo
        S.GetPvpTalentInfo = function(id) return RI.PVP[id] or info and info(id) end
        local own = S.GetSpecializationInfo
        S.GetSpecializationInfo = function(i, a, b, c, d, e, classID)
            if classID == 6 then
                local id = ({ 250, 251, 252 })[i]
                if id then return id, ({ "Blood", "Frost", "Unholy" })[i], "", 1, "DAMAGER", 1 end
                return nil
            end
            return own(i, a, b, c, d, e, classID)
        end
        local byID = _G.GetSpecializationInfoByID
        _G.GetSpecializationInfoByID = function(id, sex)
            local n = ({ [250] = "Blood", [251] = "Frost", [252] = "Unholy" })[id]
            if n then return id, n, "", 135773, "DAMAGER", "DEATHKNIGHT", "Death Knight" end
            return byID and byID(id, sex)
        end
        C_Traits.GenerateInspectImportString = function(unit) RI.state.asked[#RI.state.asked + 1] = unit; return spec.code or "CsPAAAAA" end
        C_TransmogCollection = C_TransmogCollection or {}
        C_TransmogCollection.GetInspectItemTransmogInfoList = function() return spec.look or { { appearanceID = 1 } } end
        _G.DressUpItemTransmogInfoList = function(list) RI.state.dressed[#RI.state.dressed + 1] = list end
        _G.UnitEffectiveLevel = function(unit) return spec.effective or UnitLevel(unit) end
        _G.EFFECTIVE_LEVEL_FORMAT, _G.VIEW_IN_DRESSUP_FRAME = "%s (%s)", "View in Dressing Room"
        _G.TALENT_FRAME_INSPECT_COPY_BUTTON_TEXT, _G.TALENT_NOT_SELECTED = "Copy Loadout Code", "Talent not selected."
    end
end

RI.UNITS = {
    player = { name = "Daylight", class = "DEATHKNIGHT", level = 80, isPlayer = true, guid = "Player-1" },
    target = { name = "Deathlandia", class = "DEATHKNIGHT", race = "Mag'har Orc", level = 80, isPlayer = true, guid = "Player-2", guild = "Embers" },
}

-- Frames of the world: timers, the follower's look, the moves.
function RI.Go(n)
    for _ = 1, n or 30 do
        stub.RunTimers(); DaylightUI.Win.Followers.Tick()
        local d, m = DaylightUI.Win.Feel.Driver(), DaylightUI.Motion.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

return RI
