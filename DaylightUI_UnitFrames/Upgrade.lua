-- Upgrades for saved unit frame settings, one profile at a time. Runs on the
-- active profile when the module loads (ns.Build), and from the core on a new
-- profile copied from another (DB.RunUpgrades), so old settings never land
-- unconverted. Each step runs once per profile (uf.groupFrames holds the last
-- one done) and handles full and sparse tables alike, since a saved profile
-- only keeps what differs from the defaults.

local _, ns = ...
local DUI = DaylightUI

ns.UPGRADE_STEPS = {}

-- A read-only view of t with defaults filling the gaps. t may be nil.
function ns.WithDefaults(t, defaults)
    return setmetatable({}, { __index = function(_, k)
        local v = nil
        if type(t) == "table" then v = t[k] end
        if v == nil then return defaults[k] end
        return v
    end })
end

-- The frames' scale relative to UIParent's (general.scale).
function ns.ScaleOf(general) return tonumber(general and general.scale) or 1 end

-- Moves a saved spot (a CENTER offset from UIParent's CENTER, in UIParent
-- units, as Movers stores it) so a box of the new size keeps the old box's
-- top-left corner. r is the frame's scale relative to UIParent's.
function ns.KeepTopLeft(pos, oldW, oldH, newW, newH, r)
    return { pos[1] + (newW - oldW) * r / 2, pos[2] - (newH - oldH) * r / 2 }
end

-- Converts a default spot (a point on UIParent's same point, x/y in the
-- frame's own units) to Movers' saved format, for a W x H box at scale r.
function ns.SpotCentre(point, x, y, W, H, r)
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    local cx, cy = x * r, y * r
    if point:find("LEFT") then cx = -uw / 2 + (x + W / 2) * r
    elseif point:find("RIGHT") then cx = uw / 2 + (x - W / 2) * r end
    if point:find("TOP") then cy = uh / 2 + (y - H / 2) * r
    elseif point:find("BOTTOM") then cy = -uh / 2 + (y + H / 2) * r end
    return { cx, cy }
end

-- 1: the corner crown's pixel size has its own key (leaderPx). leaderSize is
-- now only the tab crown's scale (player, target, focus, party).
ns.UPGRADE_STEPS[1] = function(uf)
    for _, key in ipairs({ "raid", "healer", "healerParty" }) do
        local t = uf[key]
        if type(t) == "table" and type(t.leaderSize) == "number" then
            t.leaderPx, t.leaderSize = t.leaderSize, nil
        end
    end
end

-- 2: the party is now one holder instead of four frames hung off the first.
-- A saved spot (the first frame's center) moves to the holder's center so the
-- first frame stays on the same pixel.
ns.UPGRADE_STEPS[2] = function(uf, pos, general)
    local at = pos["unitframes.party"]
    if type(at) ~= "table" then return end
    local party = ns.WithDefaults(uf.party, ns.DEFAULTS.party)
    local count = ns.Party.Count(party)
    local w, h = ns.Group.Footprint(party, count, party.direction == "rows")
    pos["unitframes.party"] = ns.KeepTopLeft(at, party.width, party.height, w, h, ns.ScaleOf(general))
end

-- 3: the party buff spots "below"/"above" used to mean under the debuffs / over
-- the frame. Those words now mean inside the frame, as on tiles.
ns.UPGRADE_STEPS[3] = function(uf)
    local party = uf.party
    if type(party) ~= "table" then return end
    if party.buffsAt == "below" then party.buffsAt = "under"
    elseif party.buffsAt == "above" then party.buffsAt = "over" end
end


-- What a tile look carries over to the party: the settings both have.
ns.SHARED_TILE_KEYS = { "width", "height", "spacing", "groupSpacing", "perLine", "sortBy", "showName",
    "showPercent", "healthText", "healthTextX", "healthTextY", "percentSign", "hideFullHealth", "showPower",
    "powerHeight", "showMarker", "markerSize", "markerPos", "showLeader", "leaderPos", "leaderPx",
    "leaderHideInCombat", "showRole", "rolePos", "roleSize", "roleHideDamage", "roleHideInCombat",
    "predictHeals", "predictAbsorbs", "showThreat", "showDispel", "dispelSize", "dispelHighlight",
    "dispelGlow", "dispelAlpha", "dispelOnlyMine", "dispelPos", "fade", "fillVertical", "nameAlign",
    "nameX", "nameY", "showBuffs", "buffFilter", "buffsAt", "buffSize", "maxBuffs", "buffSpacing",
    "buffRows", "nameColor", "nameCustom" }

-- Plus the party pieces a tile doesn't have.
ns.TILE_PIECES = { portrait = "none", nameOnBar = true, slant = false, showDebuffs = false,
                   showLevel = false, showPvP = false, bigNumber = false }

local copy = DUI.DB.Copy

-- The raid tiles' buff defaults before they became an aura group (step 7).
-- Step 4 reads a raid look over these, as it did when it shipped.
local OLD_RAID_BUFFS = { showBuffs = false, buffFilter = "mine", buffsAt = "below", buffSize = 14, maxBuffs = 4,
                         buffSpacing = 2, buffRows = 1 }
local function oldRaidDefaults()
    local t = {}
    for k, v in pairs(ns.DEFAULTS.raid) do t[k] = v end
    for k, v in pairs(OLD_RAID_BUFFS) do t[k] = v end
    return t
end

-- A tile look (src read over its defaults) converted to party settings.
function ns.TileLook(src, defaults)
    local view, out = ns.WithDefaults(src, defaults), {}
    for _, k in ipairs(ns.SHARED_TILE_KEYS) do
        local v = view[k]
        if v ~= nil then out[k] = copy(v) end
    end
    for k, v in pairs(ns.TILE_PIECES) do out[k] = v end
    -- With a single group, "Group, then role" is just role.
    if out.sortBy == "grouprole" then out.sortBy = "role" end
    return out
end

local function ensure(t, k)
    if type(t[k]) ~= "table" then t[k] = {} end
    return t[k]
end

-- 4: "Use raid frames in a party" was removed. A party that ran as raid tiles
-- becomes party buttons with the same look in the same spot. Healer frames
-- take priority (step 5, which also keeps the first healer layout,
-- raid.underPlayer, as is). "auto" was also removed from the raid's direction:
-- the raid only shows in a raid, where auto meant columns.
ns.UPGRADE_STEPS[4] = function(uf, pos, general)
    local raid = ensure(uf, "raid")
    if raid.underPlayer ~= nil then return end
    local wasOn = raid.inParty == true and raid.enabled ~= false and uf.healerFrames ~= true
    local inPartyDir = raid.direction == "auto" and "rows" or raid.direction
    raid.inParty = nil
    if raid.direction == "auto" then raid.direction = "columns" end
    if not wasOn then return end
    local party = ensure(uf, "party")
    for k, v in pairs(ns.TileLook(raid, oldRaidDefaults())) do party[k] = v end
    party.direction = inPartyDir or "columns"
    party.hideSelf = raid.hideSelf == true
    -- The tiles showed in a party regardless of the party frames' own switch.
    party.enabled = true
    -- No default for it: the tiles' own value, or General's (nil).
    party.fade = copy(raid.fade)
    local rt = ns.WithDefaults(uf.raidText, ns.DEFAULTS.raidText)
    local pt = ensure(uf, "partyText")
    pt.name, pt.percent = rt.name, rt.percent
    -- In a party the tiles held the same spot the party's holder does now.
    if type(pos["unitframes.raid"]) == "table" then
        pos["unitframes.party"] = { pos["unitframes.raid"][1], pos["unitframes.raid"][2] }
    else
        -- Never moved: use the raid's default spot (top left) for the party's footprint.
        local view = ns.WithDefaults(party, ns.DEFAULTS.party)
        local w, h = ns.Group.Footprint(view, ns.Party.Count(view), view.direction == "rows")
        pos["unitframes.party"] = ns.SpotCentre("TOPLEFT", 20, -220, w, h, ns.ScaleOf(general))
    end
end

-- The old healer frame defaults, so a profile saved with them (holding only
-- what differed) can be read back in full.
ns.OLD_HEALER = {
    healer = { enabled = true, width = 60, height = 56, spacing = 4, groupSpacing = 4,
               direction = "auto", perLine = 5, sortBy = "group", groups = 8, showName = true, showPercent = true,
               healthText = "missing", healthTextX = 0, healthTextY = 0, slant = false, showPower = true,
               powerHeight = 4, showMarker = true, predictHeals = true, predictAbsorbs = true, showThreat = true,
               showDispel = true, dispelSize = 14, dispelHighlight = "none", dispelAlpha = 0.3, dispelOnlyMine = true,
               showLeader = true, dispelPos = "topright", rolePos = "bottomleft", roleSize = 11,
               markerPos = "bottomright", markerSize = 11, leaderPos = "topleft", leaderPx = 11,
               roleHideDamage = false, roleHideInCombat = false, leaderHideInCombat = false,
               percentSign = false, fillVertical = false, showRole = true, hideSelf = false, nameAlign = "center",
               nameX = 0, nameY = 0, showBuffs = true, buffFilter = "mine", buffsAt = "below", buffSize = 14,
               maxBuffs = 4, buffSpacing = 2, buffRows = 1, hideFullHealth = false },
    healerText = { name = 11, percent = 10, cast = 9, big = 12 },
    healerPartyText = { name = 11, percent = 10, cast = 9, big = 12 },
}
ns.OLD_HEALER.healerParty = ns.OLD_HEALER.healer   -- the same defaults

local function view(uf, key) return ns.WithDefaults(uf[key], ns.OLD_HEALER[key]) end

-- Tile settings the healer tiles had no default for. Unset, they used
-- General's out-of-combat opacity and the global name color, so party and raid
-- take the tiles' value or none, never their own old one.
local NO_DEFAULT = { "fade", "nameColor", "nameCustom" }

-- 5: healer frames were removed. Their party tiles become the party's settings
-- and their raid tiles the raid's, each in its own spot (in Movers' terms, so
-- the first tile lands where it was). Then every old key is removed. Older
-- healer layouts are brought up to the last one first.
ns.UPGRADE_STEPS[5] = function(uf, pos, general)
    local raid = ensure(uf, "raid")
    -- The first layout: raid tiles under the player, set on the raid itself.
    if raid.underPlayer ~= nil then
        raid.underPlayer = nil
        uf.healerFrames = true
        local healer = ensure(uf, "healer")
        for _, k in ipairs({ "direction", "width", "height", "spacing", "groupSpacing", "showPercent",
                             "healthText", "showPower", "powerHeight", "showDispel", "dispelSize" }) do
            if raid[k] ~= nil then healer[k] = raid[k] end
            raid[k] = nil
        end
        raid.direction = "columns"
        if type(uf.raidText) == "table" and uf.raidText.name then
            ensure(uf, "healerText").name, uf.raidText.name = uf.raidText.name, nil
        end
        if pos["unitframes.raid"] then
            pos["unitframes.healer"], pos["unitframes.raid"] = pos["unitframes.raid"], nil
        end
        if type(uf.pet) == "table" then uf.pet.beside = nil end
    end
    -- One set of tiles for both party and raid, before they were split.
    if type(uf.healerParty) ~= "table" or not uf.healerParty.split then
        local hp, ht = ensure(uf, "healerParty"), ensure(uf, "healerPartyText")
        for k, v in pairs(type(uf.healer) == "table" and uf.healer or {}) do hp[k] = copy(v) end
        for k, v in pairs(type(uf.healerText) == "table" and uf.healerText or {}) do ht[k] = v end
    end
    if uf.healerFrames == true then
        local r = ns.ScaleOf(general)
        local hp, hr = view(uf, "healerParty"), view(uf, "healer")
        local hpt, hrt = view(uf, "healerPartyText"), view(uf, "healerText")
        local ln = type(general.lastNames) == "table" and general.lastNames or nil
        -- The party. With the party tiles off, the party frames showed as they
        -- were, so those stay.
        if hp.enabled ~= false then
            local oldRows = hp.direction ~= "columns"   -- auto meant a row in a party
            local ow, oh = ns.Group.Footprint(hp, 5, oldRows)
            local party = ensure(uf, "party")
            for k, v in pairs(ns.TileLook(uf.healerParty, ns.OLD_HEALER.healerParty)) do party[k] = v end
            party.direction = oldRows and "rows" or "columns"
            party.hideSelf = hp.hideSelf == true
            -- The tiles showed in a party regardless of the party frames' own switch.
            party.enabled = true
            for _, k in ipairs(NO_DEFAULT) do party[k] = copy(hp[k]) end
            local pt = ensure(uf, "partyText")
            pt.name, pt.percent, pt.big = hpt.name, hpt.percent, hpt.big
            local nw, nh = ns.Group.Footprint(party, ns.Party.Count(party), party.direction == "rows")
            local at = pos["unitframes.healerParty"] or ns.SpotCentre("BOTTOM", 0, 140, ow, oh, r)
            pos["unitframes.party"] = ns.KeepTopLeft(at, ow, oh, nw, nh, r)
            -- First and last names: use the tiles' switch.
            if ln then
                local v = ln.healerParty
                if v == nil or v == true then v = "full" elseif v == false then v = "first" end
                ln.party = v
            end
        end
        -- The raid.
        for k in pairs(ns.OLD_HEALER.healer) do raid[k] = copy(hr[k]) end
        for _, k in ipairs(NO_DEFAULT) do raid[k] = copy(hr[k]) end
        if raid.direction == "auto" then raid.direction = "columns" end
        local rt = ensure(uf, "raidText")
        rt.name, rt.percent, rt.big = hrt.name, hrt.percent, hrt.big
        if pos["unitframes.healer"] then
            pos["unitframes.raid"] = { pos["unitframes.healer"][1], pos["unitframes.healer"][2] }
        else
            local rw, rh = ns.Group.Footprint(raid, 40, raid.direction == "rows")
            pos["unitframes.raid"] = ns.SpotCentre("BOTTOM", 0, 140, rw, rh, r)
        end
        if ln then
            local v = ln.healer
            if v == nil or v == true then v = "full" elseif v == false then v = "first" end
            ln.raid = v
        end
    end
    uf.healerFrames, uf.healer, uf.healerText, uf.healerParty, uf.healerPartyText = nil, nil, nil, nil, nil
    raid.inParty = nil
    pos["unitframes.healer"], pos["unitframes.healerParty"] = nil, nil
    if type(general.lastNames) == "table" then
        general.lastNames.healer, general.lastNames.healerParty = nil, nil
    end
end

-- 6: combo points' "Gradient" switch became a color choice (Color). A profile
-- that had it on picks "gradient".
ns.UPGRADE_STEPS[6] = function(uf)
    local combo = uf.combo
    if type(combo) ~= "table" then return end
    -- colorMode came with this step, so a value already there is the default
    -- filled in at login, never a pick.
    if combo.gradient == true then combo.colorMode = "gradient" end
    combo.gradient = nil
end

-- 7: raid tile buffs became an aura group (AuraGroups.lua). The old keys move
-- into raid.auras.buffs with each old spot renamed, so a tile's buffs stay
-- where they were.
ns.UPGRADE_STEPS[7] = function(uf)
    local raid = uf.raid
    if type(raid) ~= "table" then return end
    local AT = { below = { "bottomleft", "right" }, above = { "topleft", "right" }, left = { "outleft", "left" },
                 right = { "outright", "right" }, top = { "above", "right" }, bottom = { "below", "right" } }
    local MOVE = { showBuffs = "show", buffFilter = "which", buffSize = "size", maxBuffs = "max",
                   buffSpacing = "spacing", buffRows = "rows" }
    local b = {}
    for old, new in pairs(MOVE) do
        if raid[old] ~= nil then b[new] = raid[old] end
        raid[old] = nil
    end
    local at = AT[raid.buffsAt]
    if at then b.spot, b.grow = at[1], at[2] end
    raid.buffsAt = nil
    if next(b) == nil then return end
    if type(raid.auras) ~= "table" then raid.auras = {} end
    if type(raid.auras.buffs) ~= "table" then raid.auras.buffs = {} end
    for k, v in pairs(b) do raid.auras.buffs[k] = v end
end

-- 8: the cast bars' attach switch became a position (at). Detached becomes
-- "free" (its own mover), attached becomes each bar's default spot.
ns.UPGRADE_STEPS[8] = function(uf)
    for _, key in ipairs({ "playerCastbar", "targetCastbar", "focusCastbar" }) do
        local c = uf[key]
        if type(c) == "table" then
            -- at came with this step: a value already there is the default
            -- filled in at login.
            if c.attach == false then c.at = "free" end
            c.attach = nil
        end
    end
end

-- 9: party debuffs and buffs became aura groups (AuraGroups.lua). The old keys
-- move into party.auras with each old spot renamed, so they stay where they
-- were. Uses its own numbers, never the live defaults.
ns.UPGRADE_STEPS[9] = function(uf)
    local party = uf.party
    if type(party) ~= "table" then return end
    local DEBUFF = { showDebuffs = "show", debuffFilter = "which", debuffSize = "size", maxDebuffs = "max",
                     debuffSpacing = "spacing", debuffRows = "rows", debuffX = "x", debuffY = "y" }
    local BUFF = { showBuffs = "show", buffFilter = "which", buffSize = "size", maxBuffs = "max",
                   buffSpacing = "spacing", buffRows = "rows" }
    local DEBUFF_AT = { under = { "below", "left" }, over = { "above", "left" }, inBottom = { "bottomright", "left" },
                        inTop = { "topright", "left" }, left = { "outleft", "left" }, right = { "outright", "right" } }
    local BUFF_AT = { row = { "below", "right" }, under = { "below", "right" }, over = { "above", "right" },
                      below = { "bottomleft", "right" }, above = { "topleft", "right" }, left = { "outleft", "left" },
                      right = { "outright", "right" }, top = { "above", "right" }, bottom = { "below", "right" } }
    -- The old party defaults, for keys a profile never saved.
    local function old(k, default)
        local v = party[k]
        if v == nil then return default end
        return v
    end
    local d, b = {}, {}
    local at = DEBUFF_AT[party.debuffsAt]
    if at then d.spot, d.grow = at[1], at[2] end
    at = BUFF_AT[party.buffsAt]
    if at then b.spot, b.grow = at[1], at[2] end
    -- Buffs under the debuffs had their own line, offset by the debuff rows,
    -- the gap and the room for the numbers on top of each.
    if party.buffsAt == "under" and old("showDebuffs", true) == true and old("debuffsAt", "under") == "under" then
        local size, gap = old("debuffSize", 18), old("debuffSpacing", 2)
        local max = math.max(1, old("maxDebuffs", 4))
        local per = math.max(1, math.ceil(max / math.max(1, old("debuffRows", 1))))
        local rows = math.ceil(max / per)
        local h = rows * math.floor(size * 0.88 + 0.5) + (rows - 1) * (gap + 4)
        b.y = math.floor(old("debuffY", 0) - h - 11 + 0.5)
    end
    for oldKey, new in pairs(DEBUFF) do
        if party[oldKey] ~= nil then d[new] = party[oldKey] end
        party[oldKey] = nil
    end
    for oldKey, new in pairs(BUFF) do
        if party[oldKey] ~= nil then b[new] = party[oldKey] end
        party[oldKey] = nil
    end
    party.debuffsAt, party.buffsAt = nil, nil
    for key, t in pairs({ debuffs = d, buffs = b }) do
        if next(t) ~= nil then
            if type(party.auras) ~= "table" then party.auras = {} end
            if type(party.auras[key]) ~= "table" then party.auras[key] = {} end
            for k, v in pairs(t) do party.auras[key][k] = v end
        end
    end
end

-- 10: the target's debuffs and buffs sit at a spot (Spots.lua) instead of just
-- above or below. Each old side maps to the spot of the same name.
ns.UPGRADE_STEPS[10] = function(uf, _, _, run)
    local t = uf.targetAuras
    if type(t) ~= "table" then return end
    local SIDE = { above = "above", below = "below" }
    if SIDE[t.debuffsAt] then t.debuffSpot = SIDE[t.debuffsAt] end
    if SIDE[t.buffsAt] then
        t.buffSpot = SIDE[t.buffsAt]
        if run then run.picked["targetAuras.buffSpot"] = true end
    end
    t.debuffsAt, t.buffsAt = nil, nil
end

-- 11: the cast bars' and swing timers' three fill switches (Class color stays)
-- became one Fill style (fill). Priority: the Gradients page's pair, then the
-- Daylight gradient, else the plain colors.
ns.UPGRADE_STEPS[11] = function(uf)
    for _, key in ipairs({ "casts", "swing" }) do
        local c = uf[key]
        if type(c) == "table" then
            if c.pairGradient == false then
                c.fill = c.gradient == true and "daylight" or "plain"
            end
            c.gradient, c.pairGradient = nil, nil
        end
    end
end

-- 12: the Daylight gradient switch for your health bar (Colors page) became a
-- choice in the player page's Health bar color, where it always won.
ns.UPGRADE_STEPS[12] = function(uf)
    local c = uf.colors
    if type(c) ~= "table" then return end
    if c.playerDaylight == true then
        if type(uf.player) ~= "table" then uf.player = {} end
        uf.player.colorHealth = "daylight"
    end
    c.playerDaylight = nil
end

-- 13: one home each for name length and cast text size. "Shorten long names"
-- (Colors page) was removed, and each frame without its own limit takes the
-- shared one. The shared cast text size was removed, and each bar without its
-- own size takes it (unchanged it was 12, now each bar's default). A profile
-- read over the defaults has 12 (or the old default 0) for "none".
ns.UPGRADE_STEPS[13] = function(uf)
    local c = uf.colors
    if type(c) == "table" then
        if c.nameLimit == true then
            local n = tonumber(c.nameLimitLen) or 12
            for _, key in ipairs({ "player", "target", "targettarget", "pet", "focus", "party", "raid", "raid20", "raid40" }) do
                -- A raid size without its own setup follows Raid 10's.
                if type(uf[key]) == "table" or not key:find("^raid%d") then
                    if type(uf[key]) ~= "table" then uf[key] = {} end
                    local own = uf[key].nameLimitLen
                    if own == nil or own == 0 then uf[key].nameLimitLen = n end
                end
            end
        end
        c.nameLimit, c.nameLimitLen = nil, nil
    end
    local text = uf.text
    local size = type(text) == "table" and tonumber(text.cast) or nil
    for _, key in ipairs({ "playerCastbar", "targetCastbar", "focusCastbar", "swing" }) do
        local bar = uf[key]
        local own = type(bar) == "table" and bar.textSize or nil
        if own == 0 or (size and (own == nil or own == 12)) then
            if type(uf[key]) ~= "table" then uf[key] = {} end
            uf[key].textSize = size or 12
        end
    end
    if type(text) == "table" then text.cast = nil end
end

-- 14: a target or focus cast bar above or below its frame now matches the
-- frame's width (fitFrame). A player who set a custom width keeps it.
ns.UPGRADE_STEPS[14] = function(uf)
    for _, key in ipairs({ "targetCastbar", "focusCastbar" }) do
        local bar = uf[key]
        if type(bar) == "table" and bar.width ~= nil and bar.fitFrame == nil then bar.fitFrame = false end
    end
end

-- 15: swing.height no longer counts the border, which now goes around the bar.
-- A height set above the new default loses the 8 the border took on a 4K
-- screen, so the bar looks the same there and stops being eaten on smaller
-- screens. A new profile already holds the default and is left alone.
ns.UPGRADE_STEPS[15] = function(uf)
    local swing = uf.swing
    if type(swing) == "table" and type(swing.height) == "number" and swing.height > 14 then
        swing.height = math.max(14, swing.height - 8)
    end
end

-- 16: the single power bar switch for all frames (look.showPower) was replaced
-- by each frame's own Power bar switch. A profile that had it off turns each
-- frame's off, so no bar comes back.
ns.UPGRADE_STEPS[16] = function(uf)
    local look = uf.look
    if type(look) ~= "table" or type(look.showPower) == "nil" then return end
    if look.showPower == false then
        for _, key in ipairs({ "player", "target", "focus", "pet", "party", "partyPet", "raid", "raid20", "raid40" }) do
            if type(uf[key]) ~= "table" then uf[key] = {} end
            uf[key].showPower = false
        end
    end
    look.showPower = nil
end

-- 17: each cast bar sets its spell name and time on its own. The shared
-- Spell name switch and Timer pick, and each bar's one text size and color,
-- are copied to both texts of every bar so nothing looks different.
ns.UPGRADE_STEPS[17] = function(uf)
    local casts = type(uf.casts) == "table" and uf.casts or {}
    for _, key in ipairs({ "playerCastbar", "targetCastbar", "focusCastbar", "partyCastbar" }) do
        local bar = type(uf[key]) == "table" and uf[key] or nil
        local size = bar and tonumber(bar.textSize)
        local color = bar and type(bar.textColor) == "table" and bar.textColor or nil
        local spell, time = {}, {}
        if size then spell.size, time.size = size, size end
        if color then
            spell.color = { color[1], color[2], color[3] }
            time.color = { color[1], color[2], color[3] }
        end
        if casts.showName == false then spell.show = false end
        if casts.timer == "none" then time.show = false elseif casts.timer == "total" then time.format = "total" end
        if next(spell) or next(time) then
            if not bar then bar = {}; uf[key] = bar end
            if next(spell) then bar.spell = spell end
            if next(time) then bar.time = time end
        end
        if bar then bar.textSize, bar.textColor = nil, nil end
    end
    casts.showName, casts.timer = nil, nil
end

-- 18: each frame picks its own portrait ring thickness and middle line. A
-- profile that changed the shared ones gets them on every frame with a
-- portrait, so nothing looks different.
ns.UPGRADE_STEPS[18] = function(uf)
    local looks = uf.portraits
    if type(looks) ~= "table" then return end
    local width, line = looks.ringWidth, looks.ringLine
    if type(width) == "string" or type(line) == "boolean" then
        for _, key in ipairs({ "player", "target", "focus", "party", "arena" }) do
            if type(uf[key]) ~= "table" then uf[key] = {} end
            if type(width) == "string" then uf[key].portraitRingWidth = width end
            if type(line) == "boolean" then uf[key].portraitRingLine = line end
        end
    end
    looks.ringWidth, looks.ringLine = nil, nil
end

-- 19: 1.8.0 moved the target's buffs over the frame beside its debuffs and
-- turned the player's and personal display's rows to match. Profiles from
-- before then get their rows back where they were, unless the player picked
-- them since; a brand new profile (no step done before this run) keeps the
-- new layout. The focus rows came with that change and keep it. Only values
-- that differ from a default are saved, and the table may already be filled
-- with today's defaults, so a value equal to today's default was never picked,
-- unless an earlier step in this run set it from an older pick of the player's.
ns.UPGRADE_STEPS[19] = function(uf, _, _, run)
    if not run or run.from == 0 then return end
    local function keep(t, path, now, old)
        for k, v in pairs(old) do
            if (t[k] == nil or t[k] == now[k]) and not run.picked[path .. "." .. k] then t[k] = v end
        end
    end
    local D = ns.DEFAULTS
    for key, old in pairs({ targetAuras = { buffSpot = "below", buffGrow = "left", debuffRows = 3, buffRows = 2 },
                            playerAuras = { debuffGrow = "right" } }) do
        if type(uf[key]) ~= "table" then uf[key] = {} end
        keep(uf[key], key, D[key], old)
    end
    if type(uf.personal) ~= "table" then uf.personal = {} end
    if type(uf.personal.auras) ~= "table" then uf.personal.auras = {} end
    keep(uf.personal.auras, "personal.auras", D.personal.auras, { debuffGrow = "center", buffGrow = "center" })
end

-- 20: 1.9.1 dropped the player's cast bar spot between the frames and turned a
-- bar there into a free one with every end angled and flipped, which left the
-- swing bars hanging under the player frame. The spot is back: a bar moved
-- off it that way goes back, and the swing bars fan out under it again.
ns.UPGRADE_STEPS[20] = function(uf)
    local c = uf.playerCastbar
    if type(c) ~= "table" or c.at ~= "free" then return end
    if c.slant == false or c.slantLeft ~= true or c.slantUnder ~= true then return end
    c.at, c.slantLeft, c.slantUnder = "middle", nil, nil
end

-- The personal display's angle before the Own angle switch: above 0 it was its
-- own, so the switch goes on with that lean. 0 (the default) meant the shared
-- angle, which the switch left off already gives.
ns.UPGRADE_STEPS[21] = function(uf)
    local c = uf.personal
    if type(c) ~= "table" then return end
    local a = tonumber(c.angle) or 0
    if a > 0 then c.ownAngle, c.lean = true, a end
    c.angle = 0
end

-- One flip used to lean every angled end; now each end has its own. The right
-- end keeps the old switch, so a bar flipped before flips its left end too.
-- The defaults are off, so a flip that's on was the player's.
ns.UPGRADE_STEPS[22] = function(uf)
    for _, k in ipairs({ "playerCastbar", "targetCastbar", "focusCastbar" }) do
        local c = uf[k]
        if type(c) == "table" and c.slantUnder == true then c.slantUnderLeft = true end
    end
    for _, c in pairs(uf) do
        if type(c) == "table" and c.powerSlantUnder == true then c.powerSlantUnderLeft = true end
    end
end

-- 23: portraits can be set into their frame's border, the new default.
-- Profiles from before keep the classic ring until the player picks (they are
-- asked once which look they want). A value equal to the new default in an
-- old profile was never picked: the setting didn't exist.
ns.UPGRADE_STEPS[23] = function(uf, _, _, run)
    if not run or run.from == 0 then return end
    for _, id in ipairs({ "player", "target", "focus", "party", "arena" }) do
        if type(uf[id]) ~= "table" then uf[id] = {} end
        local t = uf[id]
        if t.portraitLook == nil or t.portraitLook == "socket" then t.portraitLook = "classic" end
    end
end

-- 24: the health text got a position, inner end by default. A tall party or
-- raid tile without the large number kept it in the middle of its bottom
-- edge, so an older profile with tiles that tall keeps the middle.
ns.UPGRADE_STEPS[24] = function(uf, _, _, run)
    if not run or run.from == 0 then return end
    local look = type(uf.look) == "table" and uf.look.style or nil
    local tall = (ns.UF and ns.UF.TALL_TILE) or 36
    for _, id in ipairs({ "party", "raid", "raid20", "raid40" }) do
        local t = uf[id]
        if type(t) == "table" and t.healthTextPos == nil then
            local c = ns.WithDefaults(t, ns.DEFAULTS[id] or {})
            local style = c.style == "global" and look or c.style
            if (tonumber(c.height) or 0) >= tall and c.bigNumber ~= true and style ~= "ribbon" then
                t.healthTextPos = "center"
            end
        end
    end
end

-- 25: the target frame and target of target lost the fade's Show with a
-- target, since they only show with one. With it on they were always shown at
-- their opacity, so they become Always. With Only enemies too, Always keeps
-- an enemy target from ever fading, which is what that player asked for.
ns.UPGRADE_STEPS[25] = function(uf)
    for _, id in ipairs({ "target", "targettarget" }) do
        local f = type(uf[id]) == "table" and uf[id].fade or nil
        if type(f) == "table" then
            if f.target == true then f.mode = "never" end
            f.target, f.targetEnemy = nil, nil
        end
    end
end

-- 26: the druid resource bars were removed. The mana strip on the power bar
-- shows mana in a form, so a player who had the bars on gets the strip back
-- on, in case they had turned it off for the bars.
ns.UPGRADE_STEPS[26] = function(uf, pos)
    local pl = uf.player
    if type(pl) == "table" then
        if type(pl.druidBars) == "table" and pl.druidBars.enabled == true then pl.druidMana = nil end
        pl.druidBars = nil
    end
    pos["unitframes.druidBars"] = nil
end

-- The classic ring's shadow now grows and shrinks with the frame's own shadow.
-- A profile whose frame shadow isn't the default would see its rings' shadow
-- change size, so it keeps the old fixed one on every frame that would.
ns.UPGRADE_STEPS[27] = function(uf, _, general, run)
    if run.from <= 0 then return end
    local base = tonumber(general and general.shadowPx) or 4
    for _, key in ipairs({ "player", "target", "focus", "targettarget", "focustarget", "pet", "party", "arena" }) do
        local cfg = uf[key]
        local shell = type(cfg) == "table" and type(cfg.shell) == "table" and cfg.shell or nil
        local px = base
        if shell and shell.own == true and tonumber(shell.shadowPx) then px = tonumber(shell.shadowPx) end
        if px ~= 4 then
            if type(cfg) ~= "table" then
                cfg = {}
                uf[key] = cfg
            end
            cfg.portraitShadowFixed = true
        end
    end
end

-- A piece's own border now has its own opacity too, where it used General's.
-- One already switched on keeps the opacity it showed.
ns.UPGRADE_STEPS[28] = function(uf, _, general, run)
    if run.from <= 0 then return end
    local a = tonumber(general and general.borderAlpha)
    if not a or a == 1 then return end
    for _, cfg in pairs(uf) do
        local shell = type(cfg) == "table" and cfg.shell
        if type(shell) == "table" and shell.own == true and (shell.borderAlpha == nil or shell.borderAlpha == 1) then
            shell.borderAlpha = a
        end
    end
end

-- 29: Cleave got its own color on the swing timer. A profile from before it
-- keeps the one color for every queued attack it showed.
ns.UPGRADE_STEPS[29] = function(uf, _, _, run)
    if run.from <= 0 then return end
    if type(uf.swing) ~= "table" then uf.swing = {} end
    if uf.swing.cleaveOwn == nil then uf.swing.cleaveOwn = false end
end

-- 30: NPC portraits, one look for NPCs on every frame (icons for their creature
-- type, for new profiles). A profile from before keeps each frame's own way.
-- One using the Chibi Portraits plugin's class icons already showed its NPC
-- icons on class icon frames, so it keeps them through the plugin's set,
-- unless a 2D or 3D frame would then change too.
local function hasFacePortrait(uf)
    for k, cfg in pairs(uf) do
        if k ~= "player" and type(cfg) == "table" and (cfg.portrait == "2d" or cfg.portrait == "3d") then return true end
    end
    return false
end
local function keepNpcFaces(uf)
    if type(uf.portraits) ~= "table" then uf.portraits = {} end
    local p = uf.portraits
    if p.icons == "chibi" and not hasFacePortrait(uf) then
        p.npc, p.npcLook = true, "ChibiPortraits:chibi"
    else
        p.npc = false
    end
end
ns.UPGRADE_STEPS[30] = function(uf, _, _, run)
    if run.from <= 0 then return end
    if type(uf.portraits) ~= "table" then uf.portraits = {} end
    if uf.portraits.npc ~= nil then return end
    keepNpcFaces(uf)
end

-- Whether a profile is older than 2.8: the core's one-time 2.8 change saved
-- the experience bar's "hide when empty" switch off in every profile from
-- before it (DB.KeepEmptyXPBar), while one made since leaves it unset.
local function before28(p)
    local ip = type(p) == "table" and type(p.modules) == "table" and p.modules.InfoPanel
    local xp = type(ip) == "table" and ip.xp
    return type(xp) == "table" and xp.hideEmpty == false
end

-- 31: at login the profile already holds today's defaults when the steps run,
-- so steps 29 and 30 found Cleave's color and NPC portraits filled in (on) and
-- left them on for profiles from before. Neither setting existed then, so a
-- profile that hasn't run them gets what they meant. One that ran step 30
-- already, made before 2.8, gets its NPC portraits back off too, unless the
-- player picked a look of their own since (still on, still the default look).
-- The same trap caught step 14 (fitFrame filled in on) and step 24
-- (healthTextPos filled in as "inner"); their inputs are still there, so they
-- are done here for profiles that hadn't run them.
local OLD_CAST_WIDTH = { targetCastbar = 240, focusCastbar = 200 }   -- the widths when step 14 shipped
ns.UPGRADE_STEPS[31] = function(uf, _, _, run)
    if run.from <= 0 then return end
    if run.from < 14 then
        for key, w in pairs(OLD_CAST_WIDTH) do
            local bar = uf[key]
            if type(bar) == "table" and type(bar.width) == "number" and bar.width ~= w then bar.fitFrame = false end
        end
    end
    if run.from < 24 then
        local look = type(uf.look) == "table" and uf.look.style or nil
        local tall = (ns.UF and ns.UF.TALL_TILE) or 36
        for _, id in ipairs({ "party", "raid", "raid20", "raid40" }) do
            local t = uf[id]
            if type(t) == "table" and (t.healthTextPos == nil or t.healthTextPos == "inner") then
                local c = ns.WithDefaults(t, ns.DEFAULTS[id] or {})
                local style = c.style == "global" and look or c.style
                if (tonumber(c.height) or 0) >= tall and c.bigNumber ~= true and style ~= "ribbon" then
                    t.healthTextPos = "center"
                end
            end
        end
    end
    if run.from < 29 then
        if type(uf.swing) ~= "table" then uf.swing = {} end
        uf.swing.cleaveOwn = false
    end
    if run.from < 30 then
        keepNpcFaces(uf)
    elseif run.from == 30 and before28(run.profile) then
        local p = type(uf.portraits) == "table" and uf.portraits or {}
        local on = p.npc == nil or p.npc == true
        local look = p.npcLook == nil or p.npcLook == "daylight"
        if on and look then keepNpcFaces(uf) end
    end
end

-- 32: a frame's own Portrait menu decides what NPCs show in it. The NPC pick
-- used to cover every frame, so a frame where the two differ keeps what its
-- NPCs showed (npcFace) until its menu is used.
ns.UPGRADE_STEPS[32] = function(uf, _, _, run)
    if run.from <= 0 then return end
    local p = type(uf.portraits) == "table" and uf.portraits or {}
    local look = p.npcLook
    local face = look == "2d" or look == "3d"
    if p.npc ~= false then
        for id, d in pairs(ns.DEFAULTS) do
            if type(d) == "table" and d.portrait ~= nil and id ~= "player" then
                local cfg = type(uf[id]) == "table" and uf[id] or {}
                local mode = cfg.portrait or d.portrait
                local was = face and look or "icons"
                if mode ~= "none" and was ~= (mode == "class" and "icons" or mode) then
                    cfg.npcFace = was
                    uf[id] = cfg
                end
            end
        end
    end
    if face then p.npcLook = "daylight" end
end

-- 33: a single piece on an inside spot (level badge, elite crest, resting Zzz)
-- now sits with its middle on the spot's dot. It used to hang from the edge
-- like a row of icons, which put a big badge in the wrong row. A profile that
-- already has one on such a spot keeps where it was (levelSpotOld, crestSpotOld,
-- restSpotOld) until a spot is picked for it again.
ns.PIECE_SPOTS = { "level", "crest", "rest" }
local MOVED_SPOT = { topleft = true, top = true, topright = true, left = true, right = true,
                     bottomleft = true, bottom = true, bottomright = true }
local function keepPieceSpots(t, depth)
    for _, piece in ipairs(ns.PIECE_SPOTS) do
        if MOVED_SPOT[t[piece .. "Pos"]] then t[piece .. "SpotOld"] = true end
    end
    if depth >= 3 then return end
    for _, v in pairs(t) do
        if type(v) == "table" then keepPieceSpots(v, depth + 1) end
    end
end
ns.UPGRADE_STEPS[33] = function(uf, _, _, run)
    if run.from <= 0 then return end
    keepPieceSpots(uf, 1)
end

-- 34: new profiles start with an icon per spec. A profile from before keeps
-- the class icons it had, the new default having been filled in at login. On
-- retail Daylight UI's own class icons become its spec icons; someone with
-- other icons, 2D or 3D on a player's portrait, or none, is left alone (the
-- login question in SpecBoard.lua is for them, and for everyone on Forever).
local SPEC_ICONS = { daylight = "daylightspec", daylightbare = "daylightspecbare" }

-- A pick of an icon pack that isn't installed is drawn as Daylight UI's own.
local function goneIcon(key)
    return not ns.UF.HasIconPack() and (key:find("^spec:%d+$") ~= nil or key:find("^fabled") ~= nil)
end

local function showsOwnIcons(uf)
    for _, key in pairs(type(uf.portraits.classIcons) == "table" and uf.portraits.classIcons or {}) do
        if type(key) == "string" and not SPEC_ICONS[key] and not goneIcon(key) then return false end
    end
    local icon = false
    for _, id in ipairs({ "player", "target", "focus", "party", "arena" }) do
        local mode = type(uf[id]) == "table" and uf[id].portrait or (ns.DEFAULTS[id] or {}).portrait
        if mode == "2d" or mode == "3d" then return false end
        icon = icon or mode == "class"
    end
    return icon
end
ns.UPGRADE_STEPS[34] = function(uf, _, _, run)
    if run.from <= 0 then return end
    if type(uf.portraits) ~= "table" then uf.portraits = {} end
    local p = uf.portraits
    if p.icons == nil or p.icons == "daylightspec" then p.icons = "daylight" end
    if not DUI.IS_RETAIL or not SPEC_ICONS[p.icons] or not showsOwnIcons(uf) then return end
    p.icons = SPEC_ICONS[p.icons]
    -- Every pick left is Daylight UI's or one whose pack is gone.
    for token, key in pairs(type(p.classIcons) == "table" and p.classIcons or {}) do p.classIcons[token] = SPEC_ICONS[key] end
end

-- A spot was picked for a piece (the menu, or a drop in Design mode): from here
-- on it sits where the spot says.
function ns.PieceSpotPicked(path)
    if type(path) ~= "string" then return end
    local frame, piece = path:match("^(.+)%.(%a+)Pos$")
    if not frame then return end
    for _, name in ipairs(ns.PIECE_SPOTS) do
        if name == piece then
            local key = frame .. "." .. piece .. "SpotOld"
            if DUI:Get("UnitFrames", key) ~= nil then DUI:Set("UnitFrames", key, nil) end
            return
        end
    end
end

-- p: a profile's data { modules = {...}, positions = {...}, general = {...} }.
-- Each step also gets this run: from = the last step done before it (0 for a
-- new profile), picked = settings an earlier step set from the player's own
-- older choices ("targetAuras.buffSpot" = true), profile = p itself.
function ns.UpgradeGroupFrames(p)
    if type(p) ~= "table" then return end
    if type(p.modules) ~= "table" then p.modules = {} end
    if type(p.positions) ~= "table" then p.positions = {} end
    if type(p.general) ~= "table" then p.general = {} end
    local uf = p.modules.UnitFrames
    if type(uf) ~= "table" then
        uf = {}
        p.modules.UnitFrames = uf
    end
    local run = { from = tonumber(uf.groupFrames) or 0, picked = {}, profile = p }
    for i = run.from + 1, #ns.UPGRADE_STEPS do
        ns.UPGRADE_STEPS[i](uf, p.positions, p.general, run)
        uf.groupFrames = i
    end
end

DUI.DB.RegisterUpgrade(ns.UpgradeGroupFrames)
