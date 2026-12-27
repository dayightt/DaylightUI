-- The raid's pets: hunter and warlock pets as tiles of their own, so a healer
-- can see, target and heal them. Off by default (raid.pets.show, per raid size
-- like the rest of a raid's look).
--
-- One block of tiles beside the raid, made by the game's own pet header
-- (SecureGroupPetHeaderTemplate) through the group engine (Group.lua): it lists
-- raidpet1..40 for members whose pet is out, in raid order, filtered by the
-- raid's shown groups, and keeps that up by itself in a fight (it listens to
-- UNIT_PET). The tiles are built like raid tiles (look, border, angle, aggro,
-- target outline, health text, range fade, heals and shields) without the
-- member pieces (role, crown, ready check, power, aura rows), named on the bar
-- and painted in the owner's class colors. The block sits right or left of the
-- raid's holder, hung on it so it follows a move or a growing raid, or on its
-- own unlock handle.

local _, ns = ...
local DUI = DaylightUI
local UF = ns.UF

local RP = {}
ns.RaidPets = RP

RP.KEY = "unitframes.raidPets"
RP.SPEC = { group = "raid", compact = true, slant = "right", power = true, range = true, groupThreat = true,
            threatOnFrame = true, shell = { borderPx = UF.TAB_BORDER } }
RP.AT = { right = "Right of the raid", left = "Left of the raid", free = "Free, with its own unlock handle" }
RP.AT_ORDER = { "right", "left", "free" }
RP.PREVIEW_MAX = 10   -- the most sample pets test mode shows

-- What a pet tile leaves off, whatever the raid tiles show. The rest is the
-- raid size's own setup.
RP.OFF = { showPower = false, showMarker = false, showLeader = false, showRole = false, showReady = false,
           showSummon = false, showRez = false, showPhase = false, showDispel = false, dispelGlow = false, dispelHighlight = "none",
           privateAuras = false, sortBy = "index", nameTag = false }

local EMPTY = {}

local function db() return ns.module and ns.module.db end

-- A raid setup's pet settings.
function RP.Settings(cfg)
    local p = type(cfg) == "table" and cfg.pets
    return type(p) == "table" and p or EMPTY
end

function RP.At(cfg)
    local at = RP.Settings(cfg).at
    return RP.AT[at] and at or "right"
end

-- The pet tiles' setup from a raid setup: the raid's, with the pets' size and
-- line length and without the member pieces. Made once per raid table and
-- reused, since it's read for every tile.
local views = setmetatable({}, { __mode = "k" })
function RP.ConfigFrom(cfg)
    if type(cfg) ~= "table" then return nil end
    local v = views[cfg]
    if not v then
        v = setmetatable({}, { __index = cfg })
        views[cfg] = v
    end
    for k, x in pairs(RP.OFF) do v[k] = x end
    local p = RP.Settings(cfg)
    v.width = math.max(10, (tonumber(cfg.width) or 72) + (tonumber(p.extraWidth) or 0))
    v.height = math.max(8, (tonumber(cfg.height) or 28) + (tonumber(p.extraHeight) or 0))
    local per = tonumber(p.perLine)
    v.perLine = per and per >= 1 and math.floor(per) or ns.Group.PER_GROUP
    return v
end

-- The setup in use: the raid size the raid is laid out for.
function RP.Config()
    local cfg, text, d = ns.Raid.group.opts.config()
    if not cfg then return nil end
    return RP.ConfigFrom(cfg), text, d
end

-- Pets are on for the raid size in use, and the raid frames are.
function RP.Shows(cfg)
    local d = db()
    return d ~= nil and d.raid.enabled == true and RP.Settings(cfg).show == true
end

-- The owner of a pet unit: raidpet7 -> raid7, partypet2 -> party2, pet -> you.
function RP.OwnerOf(unit)
    if type(unit) ~= "string" then return nil end
    if unit == "pet" then return "player" end
    local kind, n = unit:match("^(%a+)pet(%d+)$")
    if kind == "raid" or kind == "party" then return kind .. n end
    return nil
end

-- The tile's owner class, for its bar and name (UF.UpdateIdentity, Colors.lua).
function RP.Owner(b, unit)
    local owner = RP.OwnerOf(unit)
    b.ownerClass = owner and UF.ClassOf(owner) or nil
end

-- Sample pets for test mode: one for each sample hunter and warlock in the
-- sample raid, in its order, from the raid's shown groups.
function RP.Samples(cfg)
    local list = {}
    if type(cfg) ~= "table" then return list end
    for i = 1, ns.Raid.PreviewCount(cfg) do
        local owner = ns.Raid.PreviewSample(i, cfg)
        local pet = owner and ns.PartyPets.SAMPLES[owner.class]
        if pet then
            local s = {}
            for k, v in pairs(pet) do s[k] = v end
            s.class = owner.class
            list[#list + 1] = s
            if #list >= RP.PREVIEW_MAX then break end
        end
    end
    RP.sampleList = list
    return list
end

-- The Raid page's preview pet: a hunter's.
function RP.FullSample()
    local s = {}
    for k, v in pairs(ns.PartyPets.SAMPLES.HUNTER) do s[k] = v end
    s.class = "HUNTER"
    return s
end

RP.group = ns.Group.New({
    key = "raidpet", name = "DaylightUIRaidPets", spec = RP.SPEC, maxCount = ns.Raid.GROUPS * ns.Raid.PER_GROUP,
    template = "SecureGroupPetHeaderTemplate", plain = true, scaleKey = "unitframes.raid",
    previewOf = ns.Raid.group, previewMax = RP.PREVIEW_MAX,
    attrs = { showRaid = true, showParty = false, showPlayer = true, showSolo = false },
    config = function() return RP.Config() end,
    isOn = function(cfg) return RP.Shows(cfg) end,
    count = function(cfg) return ns.Raid.Room(cfg, ns.Raid.ShownSize()) end,
    previewCount = function(cfg) return #RP.Samples(cfg) end,
    visibility = function(cfg) return ns.Raid.group.opts.visibility(cfg) end,
    sampleFor = function(i, cfg) return (RP.sampleList or RP.Samples(cfg))[i] end,
    fullSample = function() return RP.FullSample() end,
    sampleUnit = function(i) return "raidpet" .. i end,
    unitChanged = function(b, unit) RP.Owner(b, unit) end,
    -- A pet's health wakes the raid's fade, which its tiles share (Units.lua).
    dress = function(b) b.wakeKey = "UnitFrames.raid" end,
})
RP.buttons = RP.group.buttons

function RP.Create()
    local holder = RP.group:Create()
    RP.holder, RP.header = holder, RP.group.header
    holder:SetSize(1, 1)
    return holder
end

-- Where its free handle starts: just right of the raid as it is now.
function RP.Default()
    local raid = ns.Raid.holder
    local x, y = DUI.Movers.Position("unitframes.raid")
    if type(x) ~= "number" or type(y) ~= "number" or not raid then return { "TOPLEFT", nil, "TOPLEFT", 260, -220 } end
    local k = raid:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local rw = (raid:GetWidth() or 0) * k
    local pw = RP.holder and (RP.holder:GetWidth() or 0) * k or 0
    return { "CENTER", nil, "CENTER", x + (rw + pw) / 2 + 8, y }
end

-- Hangs the block beside the raid, by the edge its tiles start from, or hands
-- it to its own handle. Protected, out of combat only.
function RP.Place(cfg)
    local holder, raid, Movers = RP.holder, ns.Raid.holder, DUI.Movers
    if not (holder and raid and Movers.Get(RP.KEY)) then return end
    local at = RP.At(cfg)
    if at == "free" then
        if RP.attached ~= false then
            RP.attached = false
            Movers.Suspend(RP.KEY, false)
        end
        return
    end
    if RP.attached ~= true then
        RP.attached = true
        Movers.Suspend(RP.KEY, true)
    end
    local v = cfg.growUp == true and "BOTTOM" or "TOP"
    local gap = tonumber(cfg.groupSpacing) or 4
    holder:ClearAllPoints()
    if at == "left" then
        holder:SetPoint(v .. "RIGHT", raid, v .. "LEFT", -gap, 0)
    else
        holder:SetPoint(v .. "LEFT", raid, v .. "RIGHT", gap, 0)
    end
end

-- Lays the pets out for the raid size in use, right after the raid itself
-- (Raid.LayoutNow). Protected, use DUI.AfterCombat.
function RP.Layout(d)
    if not RP.header then return end
    local cfg, text = RP.Config()
    if not cfg then return end
    local inParty = ns.Raid.InParty(d.raid)
    RP.header:SetAttribute("showParty", inParty)
    RP.group:Layout(cfg, text, d.range)
    RP.Place(cfg)
end

function RP.ShowPreview(on)
    local cfg = RP.Config()
    RP.group:ShowPreview(on and cfg ~= nil and RP.Shows(cfg))
end

-- Every shown pet tile: the owner's class again (someone else may now hold
-- that raid slot), and a redraw when the owner's pet changed.
local function refresh(owner)
    for _, b in ipairs(RP.buttons) do
        local u = b.unitToken
        if type(u) == "string" and (owner == nil or RP.OwnerOf(u) == owner) then
            RP.Owner(b, u)
            if UnitExists(u) then UF.UpdateAll(b, true) end
        end
    end
end
-- A filling raid or a battleground sends these in bursts, and each one redrew
-- every pet tile: they're gathered into one pass on the next frame.
local dueOwners, dueAll, armed = {}, false, false
local function refreshDue()
    armed = false
    if dueAll then
        dueAll = false
        wipe(dueOwners)
        refresh(nil)
        return
    end
    for owner in pairs(dueOwners) do
        dueOwners[owner] = nil
        refresh(owner)
    end
end
local function refreshSoon(owner)
    if owner == nil then dueAll = true else dueOwners[owner] = true end
    if armed then return end
    armed = true
    C_Timer.After(0, refreshDue)
end
DUI.RegisterEvent("GROUP_ROSTER_UPDATE", function() if RP.buttons[1] then refreshSoon(nil) end end)
DUI.RegisterEvent("UNIT_PET", function(_, unit)
    if RP.buttons[1] and type(unit) == "string" and not DUI.IsSecret(unit) then refreshSoon(unit) end
end)
