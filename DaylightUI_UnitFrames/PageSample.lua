-- Live samples for the options window's frame pages. Options/SampleStrip.lua
-- shows one above the settings on the Player, Target, Focus, Target of Target,
-- Pet, Party and Raid pages. Each is that page's own frame (one party member,
-- one raid tile), made by the same builder as the real ones, filled with a
-- sample unit and laid out from the current settings on every Refresh. They're
-- plain non-secure frames, so combat doesn't matter, and nothing here touches
-- the real frames. Parts() reports where each part of the frame is and which
-- of the page's settings a click on it opens.
--
-- A sample has s.frame (its box), s.Refresh(width, maxHeight) returning the
-- height used, s.Parts() returning { { region, label, keys, scale }, ... } for
-- the parts showing now, and s.missing: parts showing with none of their
-- settings on the page (the tests keep it empty).

local _, ns = ...
local DUI = DaylightUI
local UF, Pixel, Auras = ns.UF, DUI.Pixel, ns.Auras

local PageSample = {}
ns.PageSample = PageSample

PageSample.PAD = 6           -- room kept around the frame (crown, ring shadow)
PageSample.CHIP_ROOM = 34    -- the Cast Bars page's chips sit at the top: the bar starts below them
PageSample.OFF_ALPHA = 0.35  -- a frame turned off (its Show) is drawn faded
PageSample.PARTY_COUNT = 1   -- party members drawn: one, carrying every piece (two made Design mode confusing)

local function db() return ns.module and ns.module.db end

-- Parts: where each one is on a sample frame, and its settings

local function at(field) return function(f) return f[field] end end
local function status(icon) return function(f) return f.status and f.status.icons[icon] end end
local function restOrSwords(f) return f.status and { f.status.icons.rest, f.status.icons.combat } end

-- The name: its tab (a tile's own when its name sits outside it), or the text
-- itself when it sits on the bar (or on a style's name row, which it shares
-- with the health number).
local function nameRegion(f)
    if f.tab and f.tab:IsShown() and not f.nameRow then return f.tab end
    if f.nameTag and f.nameTagOn then return f.nameTag end
    return f.nameText
end

-- The health text, unless it's drawn as the large number, and vice versa.
local function healthText(f) if not f.bigNumber then return f.percentText end end
local function bigNumber(f) if f.bigNumber then return f.percentText end end

-- The role icon with the portrait's set, or in a corner.
local function roleRegion(f)
    local icon = f.status and f.status.icons.role
    if icon and icon:IsVisible() then return icon end
    return f.roleIcon
end

-- The sample icons a holder (Auras.HolderFor) shows now.
local function shownIcons(h)
    local out = {}
    if h and h:IsVisible() then
        for _, btn in ipairs(h.pool or {}) do
            if btn:IsShown() then out[#out + 1] = btn end
        end
    end
    return out
end

-- A frame's parts in draw order. Where parts overlap, the later one gets the
-- click. keys: its settings on the frame's own page, with "%s" standing for the
-- page's id ("%s.width" is "target.width"; text sizes live under "<id>Text").
-- Keys the page lacks are skipped. move: the settings a Design mode drag writes
-- (spot, nudge x and y; home = true means no spot, a single place it's nudged
-- from). size: the ones a grip writes (w and h, or s).
PageSample.PARTS = {
    { label = "Health bar", at = at("health"), keys = { "%s.width", "%s.height", "%s.strata", "%s.dotTint", "%s.dotSkull", "%s.backHealth", "%s.backHealthAlpha" },
      size = { w = "%s.width", h = "%s.height" } },
    -- The power bar's height grip thickens both it and the frame (link), so it
    -- grows down toward the grip and the health bar keeps its size. Its width
    -- is the frame's. A style's power line is under the frame, so it grows on its own
    -- (linkIf).
    { label = "Power bar", at = at("power"), keys = { "%s.showPower", "%s.powerHeight", "%s.powerAt", "%s.powerWidth", "%s.powerSlant", "%s.ribbonGap", "%s.regenSweep", "%s.regenTicks", "%s.backPower", "%s.backPowerAlpha" },
      size = { w = "%s.width", h = "%s.powerHeight", link = { h = "%s.height" } },
      linkIf = function(f) return not f.powerLine end },
    -- A classic or No background portrait on the frame is nudged off its place; set into the
    -- frame (2.0) it stays at the frame's end, and on its own it moves in
    -- unlock mode instead.
    { label = "Portrait", at = at("portrait"), keys = { "%s.portrait", "%s.portraitShape", "%s.portraitBox", "%s.portraitLook", "%s.portraitShade", "%s.portraitGlow", "%s.portraitDrop", "%s.portraitRing", "%s.portraitRingWidth",
                                                       "%s.portraitDragon", "%s.portraitDragonColor", "%s.portraitScale", "%s.portraitX", "%s.portraitY" },
      move = { home = true, x = "%s.portraitX", y = "%s.portraitY" },
      moveIf = function(f) return f.portraitNudge == true end },
    { label = "Card picture", at = at("backdrop"), keys = { "%s.portrait", "%s.stripHeight" } },
    -- On the bar the name moves to a spot. In its tab, the tab slides along the
    -- frame's top (tabMove, UF.TabDots). On a name row it doesn't move.
    { label = "Name", at = nameRegion, keys = { "%s.showName", "%s.namePos", "%s.nameOnBar", "%sText.name", "%s.tabHeight", "%s.nameTag",
                                               "%s.tab.at", "%s.tab.x", "%s.tab.y", "%s.tab.width", "%s.tab.own" },
      move = { spot = "%s.namePos", x = "%s.nameX", y = "%s.nameY" },
      tabMove = { spot = "%s.tab.at", x = "%s.tab.x", y = "%s.tab.y", dots = function(f) return UF.TabDots(f) end },
      -- On a card the name has one place on the art, nudged from there.
      cardMove = { home = true, x = "%s.nameX", y = "%s.nameY" },
      moveIf = function(f) return f.nameOnBar == true or not (f.tab and f.tab:IsShown()) end,
      tabIf = function(f) return f.nameOnBar ~= true and f.tab ~= nil and f.tab:IsShown() and not f.nameRow end },
    { label = "Health text", at = healthText, keys = { "%s.showPercent", "%s.healthText", "%sText.percent", "%s.healthTextPos", "%s.healthTextX", "%s.healthTextY" },
      move = { home = true, x = "%s.healthTextX", y = "%s.healthTextY" } },
    { label = "Large health number", at = bigNumber, keys = { "%s.bigNumber", "%sText.big", "%s.healthTextPos", "%s.healthTextX", "%s.healthTextY" },
      move = { home = true, x = "%s.healthTextX", y = "%s.healthTextY" } },
    { label = "Power text", at = at("powerText"), keys = { "%s.showPowerText", "%s.powerFormat", "%s.powerPercentSign", "%s.hideFullPower", "%sText.power", "%s.powerTextX", "%s.powerTextY" },
      move = { home = true, x = "%s.powerTextX", y = "%s.powerTextY" } },
    { label = "Raid marker", at = at("marker"), keys = { "%s.showMarker", "%s.markerSize", "%s.markerPos" },
      move = { spot = "%s.markerPos", x = "%s.markerX", y = "%s.markerY" }, size = { s = "%s.markerSize" } },
    { label = "Elite crest", at = at("crest"), keys = { "%s.showClassification", "%s.eliteDragon", "%s.crestCircle", "%s.eliteOutline", "%s.crestPos" },
      move = { spot = "%s.crestPos", x = "%s.crestX", y = "%s.crestY" } },
    { label = "Level", at = status("level"), keys = { "%s.showLevel", "%s.levelPos", "%s.levelCircle", "%s.levelTextSize", "%s.levelColor", "%s.media.levelFont" },
      move = { spot = "%s.levelPos", x = "%s.levelX", y = "%s.levelY" } },
    -- With the name or portrait. A party button's moves to a spot (UF.IconSpot).
    { label = "Leader crown", at = status("leader"), keys = { "%s.showLeader", "%s.leaderSize", "%s.leaderPos" },
      move = { spot = "%s.leaderPos", x = "%s.leaderX", y = "%s.leaderY" } },
    { label = "Leader crown", at = at("leaderIcon"), keys = { "%s.showLeader", "%s.leaderPos", "%s.leaderPx" },
      move = { spot = "%s.leaderPos", x = "%s.leaderX", y = "%s.leaderY" }, size = { s = "%s.leaderPx" } },
    { label = "PvP flag", at = status("pvp"), keys = { "%s.showPvP", "%s.pvpSize" } },
    -- The combat swords stand in the Zzz's place, so they open the same rows.
    { label = "Resting", at = restOrSwords, keys = { "%s.showResting", "%s.showCombat", "%s.restSize", "%s.restPos" },
      move = { spot = "%s.restPos", x = "%s.restX", y = "%s.restY" } },
    { label = "Role icon", at = roleRegion, keys = { "%s.showRole", "%s.rolePos", "%s.roleSize" },
      move = { spot = "%s.rolePos", x = "%s.roleX", y = "%s.roleY" }, size = { s = "%s.roleSize" } },
    -- Only the pet page's sample has one (f.happiness). Hidden while the
    -- switch is off, so it drops out of Design mode with it.
    { label = "Pet happiness", at = function(f) return f.happiness end,
      keys = { "%s.happiness", "%s.happinessLook", "%s.happinessSide", "%s.happinessSpot", "%s.happinessSize", "%s.happinessX", "%s.happinessY" },
      move = { spot = "%s.happinessSpot", x = "%s.happinessX", y = "%s.happinessY" },
      size = { s = "%s.happinessSize" } },
}

-- Extra texts (Add piece, Texts.lua): one part per slot, on every frame page
-- that has them.
for i, key in ipairs(ns.TEXT_SLOTS) do
    local p = "%s.texts." .. key .. "."
    PageSample.PARTS[#PageSample.PARTS + 1] = {
        label = "Extra text " .. i,
        at = function(f) return f.extraTexts and f.extraTexts[i] end,
        keys = { p .. "kind", p .. "kind2", p .. "kind3", p .. "sep", p .. "spot", p .. "size" },
        move = { spot = p .. "spot", x = p .. "x", y = p .. "y" }, size = { s = p .. "size" } }
end

-- The target's and player's own auras (a stand-in set, Auras.PlainSet, on
-- f.sampleAuras). In Design mode they move and resize like any piece.
-- prefix: the frame's aura settings.
local function auraRow(prefix, kind)
    local p = prefix .. "." .. kind
    return { label = kind == "debuff" and "Debuffs" or "Buffs",
             at = function(f) return f.sampleAuras and shownIcons(Auras.HolderFor(f.sampleAuras[kind .. "s"])) end,
             keys = { p .. "s", p .. "Size", p .. "Spot", p .. "TimeSize", p .. "CountSize" },
             move = { spot = p .. "Spot", x = p .. "X", y = p .. "Y" }, size = { s = p .. "Size" } }
end
-- Page id -> its aura settings and inner end (the side the rows grow toward).
PageSample.AURA_SETS = { target = { key = "targetAuras", side = "left" }, player = { key = "playerAuras", side = "right" },
                         focus = { key = "focusAuras", side = "right" }, pet = { key = "petAuras", side = "right" } }
if DUI.IS_RETAIL then
    PageSample.AURA_SETS.boss = { key = "bossAuras", side = "left" }
    PageSample.AURA_SETS.arena = { key = "arenaAuras", side = "left" }
end
PageSample.AURA_PARTS = {}
for id, a in pairs(PageSample.AURA_SETS) do
    PageSample.AURA_PARTS[id] = { auraRow(a.key, "debuff"), auraRow(a.key, "buff") }
end

-- The personal display's pieces (Personal.lua). Its keys are its own, so no "%s".
PageSample.PERSONAL_PARTS = {
    { label = "Health bar", at = at("healthBar"),
      keys = { "personal.width", "personal.height", "personal.showHealth", "personal.colorHealth", "personal.backHealth",
               "personal.predictHeals", "personal.predictAbsorbs", "personal.strata" },
      size = { w = "personal.width", h = "personal.height" } },
    { label = "Power bar", at = at("powerBar"), keys = { "personal.showPower", "personal.powerHeight", "personal.colorPower", "personal.backPower" },
      size = { w = "personal.width", h = "personal.powerHeight" } },
    { label = "Health text", at = at("healthText"),
      keys = { "personal.showPercent", "personal.healthText", "personal.healthTextPos", "personal.healthTextSize" } },
    { label = "Power text", at = at("powerText"),
      keys = { "personal.showPowerText", "personal.powerFormat", "personal.powerTextPos", "personal.powerTextSize" } },
    { label = "Combo points", at = at("combo"),
      keys = { "personal.combo", "personal.comboStretch", "personal.comboSize", "personal.comboHeight", "personal.comboX", "personal.comboY" },
      move = { home = true, x = "personal.comboX", y = "personal.comboY" } },
    auraRow("personal.auras", "debuff"),
    auraRow("personal.auras", "buff"),
}

-- A party member's or raid tile's own extras: its aura groups (stand-ins,
-- AuraGroups.PlainSet) and the sample dispel icon. "%s" is the page's id.
local function groupSet(key) return function(b) return b.sampleSet and b.sampleSet[key] end end
local function groupKeys(key)
    local p = "%s.auras." .. key .. "."
    return { p .. "show", p .. "spot", p .. "size", p .. "max" }
end
local function groupMove(key)
    local p = "%s.auras." .. key .. "."
    return { spot = p .. "spot", x = p .. "x", y = p .. "y" }
end
PageSample.GROUP_PARTS = {
    { label = "Debuffs", at = groupSet("debuffs"), keys = groupKeys("debuffs"), move = groupMove("debuffs"),
      size = { s = "%s.auras.debuffs.size" } },
    { label = "Crowd control", at = groupSet("cc"), keys = groupKeys("cc"), move = groupMove("cc"),
      size = { s = "%s.auras.cc.size" } },
    { label = "Buffs", at = groupSet("buffs"), keys = groupKeys("buffs"), move = groupMove("buffs"),
      size = { s = "%s.auras.buffs.size" } },
    { label = "Big defensives", at = groupSet("defensives"), keys = groupKeys("defensives"), move = groupMove("defensives"),
      size = { s = "%s.auras.defensives.size" } },
    { label = "Dispel icon", at = at("sampleDispel"), keys = { "%s.showDispel", "%s.dispelSize", "%s.dispelPos" },
      move = { spot = "%s.dispelPos", x = "%s.dispelX", y = "%s.dispelY" }, size = { s = "%s.dispelSize" } },
    { label = "Ready check", at = at("readyIcon"), keys = { "%s.showReady", "%s.readyPos", "%s.readySize" },
      move = { spot = "%s.readyPos", x = "%s.readyX", y = "%s.readyY" }, size = { s = "%s.readySize" } },
    { label = "Summon", at = at("summonIcon"), keys = { "%s.showSummon", "%s.summonPos", "%s.summonSize" },
      move = { spot = "%s.summonPos", x = "%s.summonX", y = "%s.summonY" }, size = { s = "%s.summonSize" } },
    { label = "Other phase", at = at("phaseIcon"), keys = { "%s.showPhase", "%s.phasePos", "%s.phaseSize" },
      move = { spot = "%s.phasePos", x = "%s.phaseX", y = "%s.phaseY" }, size = { s = "%s.phaseSize" } },
    { label = "Rez", at = at("rezIcon"), keys = { "%s.showRez", "%s.rezPos", "%s.rezSize" },
      move = { spot = "%s.rezPos", x = "%s.rezX", y = "%s.rezY" }, size = { s = "%s.rezSize" } },
}
-- Extra aura groups (Add piece): their stand-ins, debuffs or buffs.
for i, key in ipairs(ns.AURA_SLOTS) do
    local p = "%s.auras." .. key .. "."
    PageSample.GROUP_PARTS[#PageSample.GROUP_PARTS + 1] = {
        label = "Extra aura group " .. i,
        at = function(b)
            local slot = b.sampleSet and b.sampleSet.extra and b.sampleSet.extra[key]
            if not slot then return nil end
            local out = {}
            if slot.debuffs then out[#out + 1] = slot.debuffs end
            if slot.buffs then out[#out + 1] = slot.buffs end
            return out
        end,
        keys = { p .. "what", p .. "spot", p .. "size", p .. "max" },
        move = { spot = p .. "spot", x = p .. "x", y = p .. "y" }, size = { s = p .. "size" } }
end
-- Heal indicators (Indicators.lua). Each square moves on its own, the size is
-- shared by the set.
for i, slot in ipairs(ns.Indicators.SLOTS) do
    local p = "%s.indicators." .. slot .. "."
    PageSample.GROUP_PARTS[#PageSample.GROUP_PARTS + 1] = {
        label = "Heal indicator " .. i,
        at = function(b)
            local c = b.sampleSet and b.sampleSet.ind and b.sampleSet.ind[i]
            return c and c:IsShown() and c or nil
        end,
        keys = { "%s.indicators.show", p .. "spell", p .. "spot", "%s.indicators.size" },
        move = { spot = p .. "spot", x = p .. "x", y = p .. "y" }, size = { s = "%s.indicators.size" } }
end
PageSample.RAID_PARTS = PageSample.GROUP_PARTS
PageSample.PARTY_PARTS = {}
for _, part in ipairs(PageSample.GROUP_PARTS) do
    PageSample.PARTY_PARTS[#PageSample.PARTY_PARTS + 1] = part
end
-- A party member's pet (PartyPets.lua), on the page's sample while pets are on.
PageSample.PARTY_PARTS[#PageSample.PARTY_PARTS + 1] = {
    label = "Party pet",
    at = function(b) return b.pet and b.pet:IsShown() and b.pet or nil end,
    keys = { "partyPet.enabled", "partyPet.spot", "partyPet.x", "partyPet.y", "partyPet.width", "partyPet.height" },
    move = { spot = "partyPet.spot", x = "partyPet.x", y = "partyPet.y", dots = function(b) return ns.PartyPets.Dots(b) end },
    size = { w = "partyPet.width", h = "partyPet.height" } }
-- A party member's target (PartyTargets.lua), while they're on.
PageSample.PARTY_PARTS[#PageSample.PARTY_PARTS + 1] = {
    label = "Party target",
    at = function(b) return b.ptarget and b.ptarget:IsShown() and b.ptarget or nil end,
    keys = { "partyTarget.enabled", "partyTarget.spot", "partyTarget.x", "partyTarget.y", "partyTarget.width", "partyTarget.height" },
    move = { spot = "partyTarget.spot", x = "partyTarget.x", y = "partyTarget.y", dots = function(b) return ns.PartyTargets.Dots(b) end },
    size = { w = "partyTarget.width", h = "partyTarget.height" } }

-- The keys on a unit frames page. A page doesn't change once registered.
local pageKeys = {}
local function keysOn(id)
    if pageKeys[id] then return pageKeys[id] end
    local page = DUI.Options.GetPage("UnitFrames." .. id)
    local set = {}
    for _, group in ipairs(page and page.groups or {}) do
        for _, item in ipairs(group.items) do
            if item.key then set[item.key] = item end
        end
    end
    if page then pageKeys[id] = set end
    return set
end

-- Adds a part's spots to out: each of its regions showing now, with whichever
-- of its settings the page has. A part showing with none of them goes into
-- missing instead. scale: the frame's, for sizing spots over text.
local function fmt(pattern, id) return pattern and (string.gsub(pattern, "%%s", id)) end

-- How a part moves in Design mode: its spot and nudge keys (those the page
-- has), the dots it can drop on (owner px, top left, y down), and
-- drop(x, y) -> spot, x, y. cfg: the frame's settings (for the room
-- AuraGroups.Box leaves).
-- m: the part's move, or another of its moves (the name tab's). m.dots(owner)
-- supplies its own dots instead of the Spots ones. m.home: no spot, and its
-- single dot is where region would sit with no nudge.
local function homeDot(region, owner, xKey, yKey)
    local cx, cy = region:GetCenter()
    local left, top = owner:GetLeft(), owner:GetTop()
    -- Not laid out yet, but the drop's own measuring still places it correctly.
    if type(cx) ~= "number" or type(left) ~= "number" then return { spot = "home", x = 0, y = 0 } end
    local k = region:GetEffectiveScale() / owner:GetEffectiveScale()
    local function now(key)
        return key and tonumber(DUI:Get("UnitFrames", ns.Raid.MapKey(key))) or 0
    end
    return { spot = "home", x = cx * k - left - now(xKey), y = top - cy * k + now(yKey) }
end

local function moveOf(part, owner, id, have, cfg, region, m)
    m = m or part.move
    if not (m and cfg) then return nil end
    local xKey, yKey = fmt(m.x, id), fmt(m.y, id)
    xKey, yKey = xKey and have[xKey] and xKey or nil, yKey and have[yKey] and yKey or nil
    local spotKey, dots
    if m.home then
        local dot = (xKey or yKey) and homeDot(region, owner, xKey, yKey)
        if not dot then return nil end
        dots = { dot }
    else
        spotKey = fmt(m.spot, id)
        if not (spotKey and have[spotKey]) then return nil end
        dots = m.dots and m.dots(owner) or ns.Spots.Dots(ns.AuraGroups.Box(owner, cfg))
    end
    return { spotKey = spotKey, xKey = xKey, yKey = yKey, owner = owner, dots = dots,
             drop = function(x, y) return ns.Spots.Drop(dots, x, y) end }
end

-- How a part resizes: { keys = { w, h } or { s }, min, max, step, now,
-- resize = Spots.Resize, link }. Limits come from the page's own sliders. With
-- one size (s) they're plain numbers, with w and h they're tables like keys.
-- link[kind] = { key, now, min, max }: a setting that changes by the same amount.
local function sizeOf(part, id, have, owner)
    local z = part.size
    if not z then return nil end
    local out = { keys = {}, min = {}, max = {}, step = {}, now = {}, resize = ns.Spots.Resize }
    local any
    for _, k in ipairs({ "w", "h", "s" }) do
        local key = fmt(z[k], id)
        local item = key and have[key]
        if type(item) == "table" then
            out.keys[k], out.min[k], out.max[k], out.step[k] = key, item.min, item.max, item.step or 1
            out.now[k] = DUI:Get("UnitFrames", ns.Raid.MapKey(key))
            any = true
        end
    end
    if not any then return nil end
    local linked = z.link and (not part.linkIf or part.linkIf(owner))
    for k, pattern in pairs(linked and z.link or {}) do
        local key = fmt(pattern, id)
        local item = have[key]
        if type(item) == "table" and out.keys[k] then
            out.link = out.link or {}
            out.link[k] = { key = key, now = DUI:Get("UnitFrames", ns.Raid.MapKey(key)), min = item.min, max = item.max }
        end
    end
    if out.keys.s then out.min, out.max, out.step = out.min.s, out.max.s, out.step.s end
    return out
end

local function collect(out, missing, part, owner, id, scale, cfg)
    local found = part.at(owner)
    if found == nil then return end
    if found.GetObjectType then found = { found } end
    local regions = {}
    for _, r in ipairs(found) do
        if r:IsVisible() then regions[#regions + 1] = r end
    end
    if #regions == 0 then return end
    local have, keys = keysOn(id), {}
    for _, pattern in ipairs(part.keys) do
        local key = (string.gsub(pattern, "%%s", id))
        if have[key] then keys[#keys + 1] = key end
    end
    if #keys == 0 then
        missing[#missing + 1] = part.label
        return
    end
    for _, r in ipairs(regions) do
        local move
        if part.cardMove and owner.backdropOn then
            move = moveOf(part, owner, id, have, cfg, r, part.cardMove)
        elseif part.tabMove and part.tabIf(owner) then
            move = moveOf(part, owner, id, have, cfg, r, part.tabMove)
        elseif not part.moveIf or part.moveIf(owner) then
            move = moveOf(part, owner, id, have, cfg, r)
        end
        out[#out + 1] = { region = r, label = part.label, keys = keys, scale = scale,
                          move = move, size = sizeOf(part, id, have, owner) }
    end
end

-- Add piece (Options/SampleStrip.lua's menu in Design mode)

local function indexOf(list, v)
    for i, x in ipairs(list) do if x == v then return i end end
end

-- s.Adds() returns keys, values for the menu. s.Add(key) returns the new part's
-- label (so the strip selects it), or nil when every slot is in use.
-- auras: the frame has extra aura group slots (party, raid).
local function addable(s, id, auras)
    if not ns.Texts.FRAMES[id] then return end
    local L = DUI.L
    function s.Adds()
        local keys, values = {}, {}
        for _, kind in ipairs(ns.Texts.KINDS) do
            local k = "text:" .. kind
            keys[#keys + 1], values[k] = k, string.format(L["Text: %s"], L[ns.Texts.LABELS[kind]])
        end
        if auras then
            keys[#keys + 1], values["auras:debuffs"] = "auras:debuffs", L["Aura group: debuffs"]
            keys[#keys + 1], values["auras:buffs"] = "auras:buffs", L["Aura group: buffs"]
        end
        return keys, values
    end
    function s.Add(choice)
        local sub, what = string.match(tostring(choice), "^(%a+):(.+)$")
        if sub == "text" then
            local key = ns.Texts.Add(ns.Raid.PageFrame(id), what)
            if key then return "Extra text " .. indexOf(ns.TEXT_SLOTS, key) end
            DUI.Print(L["All four extra texts are in use: remove one first."])
        elseif sub == "auras" and auras then
            local key = ns.Texts.AddAuras(ns.Raid.PageFrame(id), what)
            if key then return "Extra aura group " .. indexOf(ns.AURA_SLOTS, key) end
            DUI.Print(L["All four extra aura groups are in use: remove one first."])
        end
    end
end

-- Drawing

local function specOf(unit)
    if unit == "arena" then return ns.Arena.Spec(1) end
    if unit == "boss" then return ns.Boss.Spec(1) end
    if unit == "partyTarget" then return ns.PartyTargets.SPEC end
    for _, spec in ipairs(ns.SPECS) do
        if spec.unit == unit then return spec end
    end
end

-- Who the sample is: you on your own frame, test mode's units elsewhere.
local function sampleUnit(id)
    if id == "player" then
        -- Resting, so the Zzz shows on the page and can be picked and dragged,
        -- and fighting, so with Combat icon on its swords show there instead.
        local s = ns.Sample.You()
        s.rest = true
        s.combat = true
        return s
    end
    if id == "arena" then return ns.Arena.SAMPLES[1] end
    if id == "boss" then return ns.Boss.SAMPLES[1] end
    if id == "partyTarget" then return ns.PartyTargets.PageSample() end
    return ns.Test.SampleFor(id)
end

-- The name tab's height above the frame's top, when it shows.
local function tabUp(f)
    if f.tab and f.tab:IsShown() then return f.tabHeight or UF.TAB_HEIGHT end
    return 0
end

-- How far a frame's own parts reach past it, in its own units: the portrait
-- ring past the outer end (and above and below when taller than the frame),
-- the name tab and its crest above the top, and Ribbon's power line below.
local function reach(f)
    local up, down = tabUp(f), f.foot or 0
    local p = f.portrait
    if p and p:IsShown() then
        local R, H, y = p:GetWidth() / 2, f:GetHeight(), f.portraitY or 0
        up, down = math.max(up, R + y - H / 2), math.max(down, R - y - H / 2)
    end
    if f.crest and f.crest:IsShown() then up = math.max(up, tabUp(f) + UF.CREST_SIZE / 2) end
    return ns.Sample.Reach(f), up, down
end

-- How far the pet happiness indicator sticks out past the frame, in the
-- frame's units: left, right, up, down. Nothing until it has been drawn.
local function happinessPast(h, f)
    if not (h and h:IsShown() and h.GetRect and f.GetRect) then return 0, 0, 0, 0 end
    local hl, hb, hw, hh = h:GetRect()
    local fl, fb, fw, fh = f:GetRect()
    if not (type(hl) == "number" and type(fl) == "number" and type(hw) == "number") then
        return 0, 0, 0, 0
    end
    return math.max(0, fl - hl), math.max(0, hl + hw - fl - fw),
           math.max(0, hb + hh - fb - fh), math.max(0, fb - hb)
end

-- Fits target (w by h, in its own units, with parts reaching past its outer
-- end, on the right when outerRight, and above and below) into width by at
-- most maxH. Shrinks to fit, never grows, centered in box. box gets the width
-- and the height used, which is returned.
-- back: how far parts reach past the inner end (the party's debuffs outside
-- it). grow: the maximum upscale (for the raid's tiny tiles).
local function fit(box, target, w, h, out, outerRight, up, down, width, maxH, back, grow)
    local pad = PageSample.PAD
    back = back or 0
    local cw, ch = w + out + back + 2 * pad, h + up + down + 2 * pad
    local scale = math.min(grow or 1, width / cw, maxH / ch)
    target:SetScale(scale)
    target:ClearAllPoints()
    local x = (out - back) / 2
    target:SetPoint("CENTER", box, "CENTER", outerRight and -x or x, (down - up) / 2)
    local used = math.min(maxH, math.ceil(ch * scale))
    box:SetSize(width, used)
    return used
end

local function refreshSingle(s, width, maxH)
    local d = db()
    if not d then return 0 end
    ns.Sample.UseSettings(d)
    local f = s.f
    local cfg, text = ns.ConfigFor(d, f.spec)
    UF.WearIcons(f, d.portraits)
    f:SetScale(1)
    f:SetSize(2 * Pixel.Snap(f, cfg.width / 2), 2 * Pixel.Snap(f, cfg.height / 2))
    UF.Layout(f, cfg, text, true)
    f.test = sampleUnit(s.id)
    UF.ShowSample(f)
    if f.happiness then
        ns.Happiness.Layout(f.happiness, cfg)
        ns.Happiness.ShowSample(f.happiness)
    end
    f:SetAlpha(cfg.enabled == false and PageSample.OFF_ALPHA or 1)
    local out, up, down = reach(f)
    local back, left, right, hup, hdown = 0, happinessPast(f.happiness, f)
    if f.spec.slant == "left" then
        out, back = math.max(out, right), left
    else
        out, back = math.max(out, left), right
    end
    up, down = math.max(up, hup), math.max(down, hdown)
    if s.auras then
        -- The frame's auras, from its page's own settings.
        local a = d[PageSample.AURA_SETS[s.id].key]
        if s.id == "target" then s.auras.aboveLift, s.auras.buffDrop = ns.TargetAuraRoom(d) end
        if s.id == "focus" then s.auras.aboveLift, s.auras.buffDrop = ns.FocusAuraRoom(d) end
        if s.id == "boss" or s.id == "arena" then s.auras.aboveLift, s.auras.buffDrop = ns.Stacks.AuraRoom(d, s.id) end
        Auras.Apply(s.auras, a)
        local top, bottom = Auras.Place(s.auras, f, cfg)
        Auras.ShowSample(s.auras, f, a, ns.Test.AURAS)
        up = math.max(up, tabUp(f) + top)
        down = math.max(down, bottom)
    end
    -- The player's draw order, over what the layout set.
    ns.Layers.ApplyTo(f, s.id)
    -- Its cast bar, when it sits on the frame (withCast): what it reaches past it.
    if s.castDraw then
        local cUp, cDown, cOut = s.castDraw(f, d)
        up, down = math.max(up, cUp), math.max(down, cDown)
        out, back = math.max(out, cOut), math.max(back, cOut)
    end
    return fit(s.frame, f, f:GetWidth(), f:GetHeight(), out, f.spec.slant == "left", up, down, width, maxH, back,
               s.Zoom())
end

-- The strip's Zoom slider: how much larger than in game a page's preview is
-- drawn (available room can still shrink it). Each page keeps its own for the
-- session. Every page except the raid's starts at in-game size.
PageSample.ZOOM_MIN, PageSample.ZOOM_MAX, PageSample.ZOOM_STEP = 1, 4, 0.5
PageSample.zoom = {}   -- page id -> its zoom

local function zoomable(s)
    function s.Zoom() return PageSample.zoom[s.id] or 1 end
    function s.SetZoom(v)
        v = tonumber(v) or 1
        PageSample.zoom[s.id] = math.max(PageSample.ZOOM_MIN, math.min(PageSample.ZOOM_MAX, v))
    end
    s.zoomRange = { min = PageSample.ZOOM_MIN, max = PageSample.ZOOM_MAX, step = PageSample.ZOOM_STEP }
end

local function newSingle(id, parent)
    local s = { id = id, missing = {} }
    s.frame = CreateFrame("Frame", nil, parent)
    zoomable(s)
    local f = CreateFrame("Button", nil, s.frame)
    UF.Build(f, specOf(id))
    f.layerPreview = true  -- Layers finds its parts on the preview, not the live frame
    f:EnableMouse(false)   -- display only, the strip's hotspots take the clicks
    s.f = f
    -- The real pet frame's indicator is a different widget. This one is only
    -- the preview, so Design mode's hotspot gets the click, not a tooltip.
    if id == "pet" then
        f.happiness = ns.Happiness.Create(f)
        if f.happiness then f.happiness:EnableMouse(false) end   -- none on retail
    end
    -- The target's and player's auras use stand-ins, since the client's
    -- containers only ever show a real unit's auras.
    local auraSet = PageSample.AURA_SETS[id]
    if auraSet then
        s.auras = Auras.PlainSet(f, auraSet.side)
        f.sampleAuras = s.auras
    end
    function s.Refresh(width, maxH) return refreshSingle(s, width, maxH) end
    -- Registered with the API as a preview. The strip keeps it permanently, so nothing reports it gone.
    DUI.APIReport.Made("unit", f, id, true)
    addable(s, id)
    function s.Parts()
        local out, missing = {}, {}
        local scale = f:GetScale()
        local cfg = db() and ns.ConfigFor(db(), f.spec)
        for _, part in ipairs(PageSample.PARTS) do collect(out, missing, part, f, id, scale, cfg) end
        for _, part in ipairs(PageSample.AURA_PARTS[id] or {}) do
            collect(out, missing, part, f, id, scale, cfg)
        end
        s.missing = missing
        return out
    end
    return s
end

local function refreshParty(s, width, maxH)
    local d = db()
    if not d then return 0 end
    ns.Sample.UseSettings(d)
    local cfg, text = d.party, d.partyText
    local g = ns.Party.group
    local first = s.members[1]
    s.holder:SetScale(1)
    local w = 2 * Pixel.Snap(first, cfg.width / 2)
    local h = 2 * Pixel.Snap(first, cfg.height / 2)
    g:LayoutSamples(s.members, s.holder, cfg, text, w, h)
    g:FillSamples(s.members, #s.members, cfg)
    for _, b in ipairs(s.members) do b:SetAlpha(cfg.enabled == false and PageSample.OFF_ALPHA or 1) end
    local fw, fh = ns.Group.Footprint(cfg, #s.members, g:PreviewRows(cfg), w, h,
        ns.Group.NestCut(cfg, g.opts.spec, s.holder))
    s.holder:SetSize(fw, fh)
    local out, up, down = reach(first)
    local gUp, gDown, gLeft, gRight = PageSample.GroupReach(cfg, first)
    if s.castDraw then
        local cUp, cDown, cOut = s.castDraw(first, d)
        gUp, gDown = math.max(gUp, cUp), math.max(gDown, cDown)
        gLeft, gRight = math.max(gLeft, cOut), math.max(gRight, cOut)
    end
    return fit(s.frame, s.holder, fw, fh, math.max(out, gLeft), first.spec.slant == "left", math.max(up, gUp),
               math.max(down, gDown), width, maxH, gRight, s.Zoom())
end

local function newParty(parent)
    local s = { id = "party", members = {}, missing = {} }
    s.frame = CreateFrame("Frame", nil, parent)
    zoomable(s)
    s.holder = CreateFrame("Frame", nil, s.frame)
    for i = 1, PageSample.PARTY_COUNT do
        local b = ns.Party.group:NewSampleButton(s.holder, i, ns.Party.DressSample)
        b.fullSample = true   -- every piece shows, so each can be dragged
        b:EnableMouse(false)   -- display only, the strip's hotspots take the clicks
        s.members[i] = b
    end
    function s.Refresh(width, maxH) return refreshParty(s, width, maxH) end
    addable(s, "party", true)
    function s.Parts()
        local out, missing = {}, {}
        local scale = s.holder:GetScale()
        for _, b in ipairs(s.members) do
            if b:IsShown() then
                local cfg = db() and db().party
                for _, part in ipairs(PageSample.PARTS) do collect(out, missing, part, b, "party", scale, cfg) end
                for _, part in ipairs(PageSample.PARTY_PARTS) do collect(out, missing, part, b, "party", scale, cfg) end
            end
        end
        s.missing = missing
        return out
    end
    return s
end

-- The raid: a few tiles in one line

PageSample.RAID_COUNT = 1   -- raid tiles drawn: one, carrying every piece
PageSample.RAID_ZOOM = 3    -- raid tiles are small, so start this much bigger (the strip's Zoom slider)
PageSample.zoom.raid = PageSample.RAID_ZOOM

-- How far a party member's or tile's aura groups, icons and name reach past
-- it: up, down, left, right, in its own units. Only outside spots reach out,
-- past the name tab and portrait ring where present.
function PageSample.GroupReach(cfg, b)
    local up, down, left, right = 0, 0, 0, 0
    local box = ns.AuraGroups.Box(b, cfg)
    local list = {}
    for _, def in ipairs(ns.AuraGroups.DEFS) do
        list[#list + 1] = { b.sampleSet and b.sampleSet[def.key], type(cfg.auras) == "table" and cfg.auras[def.key] }
    end
    for _, key in ipairs(ns.AURA_SLOTS) do
        local slot = b.sampleSet and b.sampleSet.extra and b.sampleSet.extra[key]
        local g = type(cfg.auras) == "table" and cfg.auras[key]
        if slot then
            list[#list + 1] = { slot.debuffs, g }
            list[#list + 1] = { slot.buffs, g }
        end
    end
    for _, e in ipairs(list) do
        local c, g = e[1], e[2]
        if c and c:IsShown() and type(g) == "table" then
            local w, h, gap = c:GetWidth(), c:GetHeight(), ns.Spots.GAP
            local x, y = tonumber(g.x) or 0, tonumber(g.y) or 0
            local s = g.spot or ""
            w = ns.Spots.Out(s, g.cornerGrow, w, tonumber(g.size))
            if s == "above" or s:find("^outtop") then up = math.max(up, h + gap + box.above + y) end
            if s == "below" or s:find("^outbottom") then down = math.max(down, h + gap + box.below - y) end
            if s:find("^out.*left$") then left = math.max(left, w + gap + box.outL - x) end
            if s:find("^out.*right$") then right = math.max(right, w + gap + box.outR + x) end
        end
    end
    -- Marker, crown, role and dispel icons at an outside spot, shown or not,
    -- since AuraGroups.Corners reserves them.
    for _, k in ipairs(ns.AuraGroups.CORNER_ICONS) do
        local s, size = cfg[k[2]], (tonumber(cfg[k[3]]) or 0) + ns.Spots.GAP
        if cfg[k[1]] ~= false and type(s) == "string" then
            if s == "above" or s:find("^outtop") then up = math.max(up, size) end
            if s == "below" or s:find("^outbottom") then down = math.max(down, size) end
            if s:find("^out.*left$") then left = math.max(left, size) end
            if s:find("^out.*right$") then right = math.max(right, size) end
        end
    end
    -- A party member's pet (PartyPets.lua).
    local pu, pd, pl, pr = ns.PartyPets.Reach(b)
    up, down, left, right = math.max(up, pu), math.max(down, pd), math.max(left, pl), math.max(right, pr)
    -- And their target (PartyTargets.lua).
    pu, pd, pl, pr = ns.PartyTargets.Reach(b)
    up, down, left, right = math.max(up, pu), math.max(down, pd), math.max(left, pl), math.max(right, pr)
    local pos = cfg.namePos
    if type(pos) == "string" and pos:find("^out") and cfg.showName ~= false then
        local w = b.nameText:GetStringWidth()
        w = (type(w) == "number" and w or 40) + 4
        if pos:find("left$") then left = math.max(left, w) else right = math.max(right, w) end
    end
    return up, down, left, right
end

local function refreshRaid(s, width, maxH)
    local d = db()
    if not d then return 0 end
    ns.Sample.UseSettings(d)
    -- The size its page edits (Raid.lua's setups by raid size).
    local cfg, text = ns.Raid.Config(d, s.size)
    -- One line across regardless of the raid's own direction, since the strip
    -- is wide and short.
    local line = setmetatable({ direction = "rows", perLine = #s.members, sortBy = "group" }, { __index = cfg })
    local g = ns.Raid.group
    local first = s.members[1]
    s.holder:SetScale(1)
    local w = 2 * Pixel.Snap(first, cfg.width / 2)
    local h = 2 * Pixel.Snap(first, cfg.height / 2)
    g:LayoutSamples(s.members, s.holder, line, text, w, h)
    g:FillSamples(s.members, #s.members, cfg)
    for _, b in ipairs(s.members) do b:SetAlpha(d.raid.enabled == false and PageSample.OFF_ALPHA or 1) end
    local fw, fh = ns.Group.Footprint(line, #s.members, true, w, h, ns.Group.NestCut(line, g.opts.spec, s.holder))
    s.holder:SetSize(fw, fh)
    local up, down, left, right = PageSample.GroupReach(cfg, first)
    -- A pet beside the tile while that size shows pets (RaidPets.lua).
    local RP, pet = ns.RaidPets, s.pet
    local pcfg, ptext = RP.ConfigFrom(cfg), text
    if pet and pcfg and RP.Shows(cfg) then
        local pg = RP.group
        local pw = 2 * Pixel.Snap(pet, pcfg.width / 2)
        local ph = 2 * Pixel.Snap(pet, pcfg.height / 2)
        pg:LayoutSamples({ pet }, s.holder, pcfg, ptext, pw, ph)
        pg:FillSamples({ pet }, 1, pcfg)
        pet:SetAlpha(d.raid.enabled == false and PageSample.OFF_ALPHA or 1)
        local gap = tonumber(cfg.groupSpacing) or 4
        pet:ClearAllPoints()
        if RP.At(cfg) == "left" then
            pet:SetPoint("TOPRIGHT", first, "TOPLEFT", -gap, 0)
            left = math.max(left, gap + pw)
        else
            pet:SetPoint("TOPLEFT", first, "TOPRIGHT", gap, 0)
            right = math.max(right, gap + pw)
        end
        down = math.max(down, ph - h)
    elseif pet then
        RP.group:FillSamples({ pet }, 0, pcfg)
    end
    return fit(s.frame, s.holder, fw, fh, left, false, up, down, width, maxH, right, s.Zoom())
end

local function newRaid(parent, size)
    local s = { id = "raid", size = size or 10, members = {}, missing = {} }
    s.frame = CreateFrame("Frame", nil, parent)
    s.holder = CreateFrame("Frame", nil, s.frame)
    zoomable(s)
    for i = 1, PageSample.RAID_COUNT do
        local b = ns.Raid.group:NewSampleButton(s.holder, i, ns.Raid.DressSample)
        b.fullSample = true   -- every piece shows, so each can be dragged
        b:EnableMouse(false)   -- display only, the strip's hotspots take the clicks
        s.members[i] = b
    end
    s.pet = ns.RaidPets.group:NewSampleButton(s.holder, 1)
    s.pet.fullSample = true
    s.pet:EnableMouse(false)
    s.pet:Hide()
    function s.Refresh(width, maxH) return refreshRaid(s, width, maxH) end
    addable(s, "raid", true)
    -- A size that follows 10 can't be changed here, so there's nothing to drag or add.
    local adds = s.Adds
    function s.Adds()
        if ns.Raid.Locked(s.size) then return {}, {} end
        return adds()
    end
    function s.Parts()
        local out, missing = {}, {}
        if ns.Raid.Locked(s.size) then
            s.missing = missing
            return out
        end
        local scale = s.holder:GetScale()
        for _, b in ipairs(s.members) do
            if b:IsShown() then
                local cfg = db() and (ns.Raid.Config(db(), s.size))
                for _, part in ipairs(PageSample.PARTS) do collect(out, missing, part, b, "raid", scale, cfg) end
                for _, part in ipairs(PageSample.RAID_PARTS) do collect(out, missing, part, b, "raid", scale, cfg) end
            end
        end
        s.missing = missing
        return out
    end
    return s
end

-- The personal display: a copy built and laid out by Personal.lua's own code,
-- with test mode's values. The real one sits under your character, often
-- faded or behind this window, and is off by default.

PageSample.PERSONAL_ZOOM = 2   -- a thin pair of bars, so start bigger (the strip's Zoom slider)
PageSample.zoom.personal = PageSample.PERSONAL_ZOOM

local function refreshPersonal(s, width, maxH)
    local d = db()
    if not d then return 0 end
    local cfg, p = d.personal, s.p
    local PR = ns.Personal
    p:SetScale(1)
    PR.Shape(p, cfg, true)
    PR.LayoutCombo(p, cfg)
    PR.FillSample(p, cfg)
    p:SetAlpha(cfg.enabled == true and 1 or PageSample.OFF_ALPHA)
    local up, down = 0, p.combo and p.combo:IsShown() and p.comboReach or 0
    local a = cfg.auras
    if type(a) == "table" then
        -- Under the bars the rows start past the combo row, as on the real one.
        s.auras.aboveLift, s.auras.buffDrop = 0, p.comboReach or 0
        Auras.Apply(s.auras, a)
        local top, bottom = Auras.Place(s.auras, p, cfg)
        Auras.ShowSample(s.auras, p, a, ns.Test.AURAS)
        up, down = math.max(up, top), math.max(down, bottom)
    end
    return fit(s.frame, p, p:GetWidth(), p:GetHeight(), 0, true, up, down, width, maxH, 0, s.Zoom())
end

local function newPersonal(parent)
    local s = { id = "personal", missing = {} }
    s.frame = CreateFrame("Frame", nil, parent)
    zoomable(s)
    local p = CreateFrame("Frame", nil, s.frame)
    ns.Personal.Build(p)
    -- Rogues and druids: their pips, a picture only, so it listens to nothing.
    p.combo = ns.Combo.Create(p)
    if p.combo then p.combo:UnregisterAllEvents() end
    s.auras = Auras.PlainSet(p, "right")
    p.sampleAuras = s.auras
    s.p = p
    function s.Refresh(width, maxH) return refreshPersonal(s, width, maxH) end
    function s.Parts()
        local out, missing = {}, {}
        local cfg = db() and db().personal
        for _, part in ipairs(PageSample.PERSONAL_PARTS) do
            collect(out, missing, part, p, "personal", p:GetScale(), cfg)
        end
        s.missing = missing
        return out
    end
    return s
end

-- The live sample for a unit frames page ("player", "target", ..., "party",
-- "raid", "personal") on parent. size is a raid page's size (10, 20 or 40).
-- Cast bars on a frame's strip. The sample is the bar on its own, drawn by the real layout (CB.Layout)
-- from the bar's settings, with the Test mode's cast in it. A chip switches the strip between the
-- frame and its bar; the Cast Bars page has one chip per kind of bar.

PageSample.CAST_KINDS = { "player", "target", "focus", "party" }
PageSample.CAST_LABELS = { player = "Your cast bar@@whose", target = "Target cast bar@@whose", focus = "Focus cast bar@@whose",
                           party = "Party cast bars@@whose", boss = "Boss cast bars@@whose", arena = "Arena cast bars@@whose" }
if DUI.IS_RETAIL then
    for _, kind in ipairs({ "boss", "arena" }) do PageSample.CAST_KINDS[#PageSample.CAST_KINDS + 1] = kind end
end
-- A real unit of each kind: the color code asks the game about it (false would error there).
local CAST_UNITS = { party = "party1", boss = "boss1", arena = "arena1" }
-- The bar's own settings a click on it can open, by field.
PageSample.CAST_FIELDS = { "at", "x", "y", "width", "height", "showIcon", "slant", "slantLeft", "slantUnder", "slantUnderLeft", "ownAngle", "lean", "reverseFill",
                           "strata", "spell.size", "time.size", "spell.show", "time.show", "target.show", "target.size", "target.color", "media.bar", "media.font" }

-- The layout CB.Layout wants for a bar standing on its own at its own size.
local function castLayout(kind, c)
    local party = kind == "party"
    return { enabled = true, at = "free", x = 0, y = 0, width = c.width, height = c.height,
             showIcon = party and true or c.showIcon, slant = c.slant, slantLeft = c.slantLeft, slantUnder = c.slantUnder, slantUnderLeft = c.slantUnderLeft, ownAngle = c.ownAngle, lean = c.lean,
             reverseFill = c.reverseFill, fitFrame = false, spell = c.spell, time = c.time, target = c.target, shell = c.shell }
end

-- CB.Layout for a preview bar: it reads h.preview and leaves the real frames alone.
local function layoutBar(h, cfg, parentCfg)
    ns.CastBar.Layout(h, cfg, parentCfg)
end

-- One bar of a kind in a stage (a frame): made once, drawn from the settings each time.
local function castBar(stage, kind)
    local unit = CAST_UNITS[kind] or kind
    local h = ns.CastBar.Create(unit, nil, nil, { kind = kind, parent = stage, preview = true })
    h:EnableMouse(false)   -- display only, the strip's hotspots take the clicks
    h.preview = true
    return h
end

-- Draws bar h of a kind centered in box, shrunk to fit width by maxH (never grown past zoom).
-- top: room kept free above it (the chips). Returns the height used.
local function drawCast(s, h, kind, width, maxH, top)
    top = top or 0
    maxH = maxH - top
    local d = db()
    local c = d and d[kind .. "Castbar"]
    if not c then h:Hide() return 0 end
    ns.Sample.UseSettings(d)
    h:SetScale(1)
    layoutBar(h, castLayout(kind, c))
    ns.CastBar.ShowSample(h, kind == "player" and ns.Test.CASTS.player or ns.Test.CASTS.target)
    local w, hh = h:GetWidth(), h:GetHeight()
    local pad = PageSample.PAD * 2
    local scale = math.min(s.Zoom(), (width - 2 * pad) / math.max(w, 1), (maxH - 2 * pad) / math.max(hh, 1))
    h:SetScale(math.max(scale, 0.1))
    h:ClearAllPoints()
    local used = math.min(maxH, math.ceil(hh * scale) + 2 * pad)
    s.frame:SetSize(width, used + top)
    h:SetPoint("CENTER", s.frame, "CENTER", 0, -top / 2)
    h:SetAlpha(c.enabled == false and PageSample.OFF_ALPHA or 1)
    h:Show()
    return used + top
end

-- The bar's spot on the strip, with whichever of its settings the page has.
-- on a frame (owner, scale, cfg given): it also moves by its x / y nudge and resizes, when nudge is on.
local function castPart(h, kind, id, owner, scale, cfg, nudge, lockW)
    local have, keys = keysOn(id), {}
    for _, field in ipairs(PageSample.CAST_FIELDS) do
        local key = kind .. "Castbar." .. field
        if have[key] then keys[#keys + 1] = key end
    end
    if #keys == 0 or not h:IsVisible() then return {} end
    local part = { region = h, label = DUI.L["Cast bar"], keys = keys, scale = scale or h:GetScale() }
    if owner and nudge then
        local pre = kind .. "Castbar."
        part.move = moveOf({}, owner, id, have, cfg, h, { home = true, x = pre .. "x", y = pre .. "y" })
        -- As wide as its frame: the width setting is off, so only the height has a grip.
        part.size = sizeOf({ size = { w = not lockW and pre .. "width" or nil, h = pre .. "height" } }, id, have, owner)
    end
    return { part }
end

-- Where a kind's bar is drawn: "alone" (standing by itself, on its own chip), "inside" (over the power
-- bar), "near" (above or below its frame, or hung under it) or "party" (a member's own pair of bars).
local function castSpot(kind, c)
    local at = ns.CastBar.At(kind, c)
    if kind == "party" then return "party", at end
    if at == "free" or at == "middle" then return "alone", at end
    if at == "power" then return "inside", at end
    return "near", at
end

-- A frame's own bars on the sample: the one inside its power bar and the one beside it, made once.
local function castBars(s, f, kind)
    if s.casts then return s.casts end
    local CB = ns.CastBar
    local bars = {}
    if kind ~= "player" and f.power then
        bars.inside = CB.Create(CAST_UNITS[kind] or kind, f, f.power, { kind = kind, preview = true })
    end
    bars.near = CB.Create(CAST_UNITS[kind] or kind, nil, nil, { kind = kind, parent = f, preview = true })
    bars.near.near = f
    for _, h in pairs(bars) do
        h:EnableMouse(false)   -- display only, the strip's hotspots take the clicks
        h.preview = true
    end
    s.casts = bars
    return bars
end

-- Draws the frame's bar on it (f, in settings d), unless it stands alone. Returns how far it reaches
-- past the frame: up, down and to each side.
local function castOnFrame(s, f, d, kind)
    local c = d[kind .. "Castbar"]
    local spot, at = "alone", nil
    if c then spot, at = castSpot(kind, c) end
    local bars = castBars(s, f, kind)
    s.castShown, s.castNudge, s.castLockW = nil, false, false
    if spot == "alone" then
        for _, h in pairs(bars) do h:Hide() end
        return 0, 0, 0
    end
    local cast = kind == "player" and ns.Test.CASTS.player or ns.Test.CASTS.target
    local shown, up, down, out
    up, down, out = 0, 0, 0
    if spot == "inside" and bars.inside then
        layoutBar(bars.inside, { enabled = true, spell = c.spell, time = c.time, target = c.target, insideTextSize = c.insideTextSize,
                                 insideTextX = c.insideTextX, insideTextY = c.insideTextY }, d[kind])
        shown = bars.inside
    else
        -- Hung under its frame (the player's "below", the others' "slide"): its width, no nudge.
        -- It really hangs from the sample frame (CB.Layout's own hang), like the game's.
        local near = bars.near
        near.under, near.hangAt = f, kind == "player" and "below" or "slide"
        local slides = at == "slide"
        local hangs = at == near.hangAt
        local hung = hangs or at == "power"
        local x, y = hung and 0 or tonumber(c.x) or 0, hung and 0 or tonumber(c.y) or 0
        local lay = at == "power" and "below" or at
        layoutBar(bars.near, { enabled = true, at = lay, x = x, y = y, drop = 0, width = c.width,
                               fitFrame = hung or c.fitFrame, height = c.height, showIcon = c.showIcon,
                               slant = slides or c.slant, slantLeft = c.slantLeft, slantUnder = not slides and c.slantUnder, slantUnderLeft = not slides and c.slantUnderLeft, ownAngle = c.ownAngle, lean = c.lean,
                               spell = c.spell, time = c.time, target = c.target, reverseFill = c.reverseFill, strata = c.strata,
                               shell = c.shell })
        shown = bars.near
        local hh, gap = bars.near:GetHeight(), ns.CastBar.AT_GAP
        if lay == "above" then
            up = tabUp(f) + gap + y + hh
        elseif hangs then
            down = hh   -- tucked under the frame, so nothing but its own height
        else
            down = (f.foot or 0) + gap - y + hh
        end
        out = math.max(0, (bars.near:GetWidth() - f:GetWidth()) / 2 + math.abs(x))
        s.castNudge = not hung
        s.castLockW = c.fitFrame ~= false
    end
    for _, h in pairs(bars) do if h ~= shown then h:Hide() end end
    ns.CastBar.ShowSample(shown, cast)
    -- A hung bar is already slid out: no slide in on every redraw.
    if shown.column and shown.slide then shown.slide:Jump(1) end
    shown:SetAlpha(c.enabled == false and PageSample.OFF_ALPHA or 1)
    shown:Show()
    s.castShown = shown
    return up, down, out
end

-- The same for a party member's bars (PartyCasts.lua lays them out and picks which shows).
local function castOnMember(s, b, d)
    local c, PC = d.partyCastbar, ns.PartyCasts
    s.castShown, s.castNudge = nil, false
    if not (c and PC) then return 0, 0, 0 end
    if c.enabled ~= true then PC.HideSample(b) return 0, 0, 0 end
    PC.Layout(b)
    if not b.casts then return 0, 0, 0 end
    local shown = PC.Shown(b)
    for _, h in pairs(b.casts) do if h ~= shown then h:Hide() end end
    ns.CastBar.ShowSample(shown, PC.SAMPLE)
    shown:Show()
    s.castShown = shown
    local at = ns.CastBar.At("party", c)
    local hh, ww, gap = shown:GetHeight(), shown:GetWidth(), PC.GAP or 0
    if at == "slide" then return 0, hh, 0 end
    if at ~= "free" then return 0, 0, 0 end
    s.castNudge = true
    if c.spot == "below" then return 0, hh + gap + (b.foot or 0), 0 end
    if c.spot == "above" then return hh + gap + tabUp(b), 0, 0 end
    return 0, 0, ww + gap + (b.ringReach or 0)
end

-- A frame page's sample, with a Cast bar chip next to a Frame one.
local function withCast(s, id)
    local kind = id
    local base = { Refresh = s.Refresh, Parts = s.Parts }
    local body = s.f or s.holder   -- what the frame is drawn in
    s.view = "frame"
    -- Only a bar standing on its own gets a chip: on the frame it shows with it.
    local function alone()
        local d = db()
        local c = d and d[kind .. "Castbar"]
        return kind ~= "party" and c ~= nil and castSpot(kind, c) == "alone"
    end
    function s.Views()
        if not alone() then return {} end
        local L = DUI.L
        return { { key = "frame", label = L["Frame"], on = s.view == "frame" },
                 { key = "cast", label = L["Cast bar"], on = s.view == "cast" } }
    end
    function s.SetView(key) s.view = key == "cast" and "cast" or "frame" end
    -- The frame's refresh draws the bar on it through this.
    function s.castDraw(f, d)
        if kind == "party" then return castOnMember(s, f, d) end
        return castOnFrame(s, f, d, kind)
    end
    local function hideOnFrame()
        s.castShown = nil
        for _, h in pairs(s.casts or {}) do h:Hide() end
    end
    function s.Refresh(width, maxH)
        if s.view == "cast" and alone() then
            body:Hide()
            hideOnFrame()
            s.castBar = s.castBar or castBar(s.frame, kind)
            return drawCast(s, s.castBar, kind, width, maxH)
        end
        s.view = "frame"
        body:Show()
        if s.castBar then s.castBar:Hide() end
        return base.Refresh(width, maxH)
    end
    function s.Parts()
        if s.view == "cast" and s.castBar then
            s.missing = {}
            return castPart(s.castBar, kind, id)
        end
        local out = base.Parts()
        local h = s.castShown
        if h and h:IsVisible() then
            local owner = s.f or s.members[1]
            local scale = (s.f or s.holder):GetScale()
            for _, part in ipairs(castPart(h, kind, id, owner, scale, db() and (s.f and ns.ConfigFor(db(), s.f.spec) or db().party), s.castNudge, s.castLockW)) do
                out[#out + 1] = part
            end
        end
        return out
    end
    return s
end

-- The Cast Bars page's sample: one bar at a time, a chip for each kind.
function PageSample.NewCasts(parent)
    local s = { id = "castbars", missing = {}, bars = {}, view = "player" }
    s.frame = CreateFrame("Frame", nil, parent)
    zoomable(s)
    function s.Views()
        local L, list = DUI.L, {}
        for _, kind in ipairs(PageSample.CAST_KINDS) do
            list[#list + 1] = { key = kind, label = L[PageSample.CAST_LABELS[kind]], on = s.view == kind }
        end
        return list
    end
    function s.SetView(key) if PageSample.CAST_LABELS[key] then s.view = key end end
    function s.Refresh(width, maxH)
        for kind, h in pairs(s.bars) do if kind ~= s.view then h:Hide() end end
        s.bars[s.view] = s.bars[s.view] or castBar(s.frame, s.view)
        local used = drawCast(s, s.bars[s.view], s.view, width, maxH, PageSample.CHIP_ROOM)
        -- Show instant casts just switched on: your bar plays one.
        local d = db()
        local on = type(d) == "table" and type(d.casts) == "table" and d.casts.instant == true
        if on and s.instantWas == false and s.view == "player" then ns.CastBar.PlayInstant(s.bars.player) end
        s.instantWas = on
        return used
    end
    -- Display only: each bar's own settings are on its frame's page.
    function s.Parts() return {} end
    return s
end

function PageSample.New(id, parent, size)
    if id == "personal" then return newPersonal(parent) end
    if id == "party" then return withCast(newParty(parent), id) end
    if id == "raid" then return newRaid(parent, size) end
    local s = newSingle(id, parent)
    for _, kind in ipairs(PageSample.CAST_KINDS) do
        if kind == id then return withCast(s, id) end
    end
    return s
end
