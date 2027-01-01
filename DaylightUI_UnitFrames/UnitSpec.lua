-- Which talent spec a player is in, for portraits that show it, and the icon
-- sets that have a picture per spec.
--
-- On retail the client knows your own spec, and someone else's is on the game's
-- tooltip for them ("Frost Mage"), with no inspect needed. Reading a tooltip
-- builds a big table, so it is only done while a spec's icon is worn somewhere,
-- and the answer is remembered for that player.
--
-- Forever has no specs: the talent tree with the most points stands for one,
-- read by the core's Specs.lua, which inspects your target and party for it.
-- That too only runs while a spec's icon is worn. Its trees go by the retail id
-- of the same spec, so a pick and an icon pack's picture fit both games.

local _, ns = ...
local DUI = DaylightUI
local UF = ns.UF
local isSecret = DUI.IsSecret
local L = DUI.L

local Spec = {}
ns.UnitSpec = Spec

Spec.FRESH = 300   -- a remembered spec is looked at again after this
Spec.MISS = 2      -- nothing found: try again this much later
Spec.TRIES = 5     -- and only this often
Spec.KEEP = 200    -- players remembered

local function plain(v)
    if isSecret(v) then return nil end
    return v
end

-- ---------------------------------------------------------------------
-- The specs there are
-- ---------------------------------------------------------------------

local lists, byID = {}, {}

-- Forever's talent trees in the order of the talent window: id, name, and the
-- icon that window gives the tree.
Spec.TREES = {
    WARRIOR = { { 71, L["Arms"], 132292 }, { 72, L["Fury"], 132347 }, { 73, L["Protection"], 132341 } },
    PALADIN = { { 65, L["Holy"], 135920 }, { 66, L["Protection"], 135893 }, { 70, L["Retribution"], 135873 } },
    HUNTER = { { 253, L["Beast Mastery"], 132164 }, { 254, L["Marksmanship"], 132222 }, { 255, L["Survival"], 132215 } },
    ROGUE = { { 259, L["Assassination"], 132292 }, { 260, L["Combat"], 132090 }, { 261, L["Subtlety"], 132320 } },
    PRIEST = { { 256, L["Discipline"], 135987 }, { 257, L["Holy"], 135920 }, { 258, L["Shadow@@specialization"], 136207 } },
    SHAMAN = { { 262, L["Elemental"], 136048 }, { 263, L["Enhancement"], 136051 }, { 264, L["Restoration"], 136052 } },
    MAGE = { { 62, L["Arcane"], 135932 }, { 63, L["Fire"], 135810 }, { 64, L["Frost"], 135846 } },
    WARLOCK = { { 265, L["Affliction"], 136145 }, { 266, L["Demonology"], 136172 }, { 267, L["Destruction"], 136186 } },
    DRUID = { { 102, L["Balance"], 136096 }, { 103, L["Feral"], 132276 }, { 105, L["Restoration"], 136041 } },
}

local function trees(token)
    local out = {}
    for i, t in ipairs(Spec.TREES[token] or {}) do
        out[i] = { id = t[1], name = t[2], icon = t[3], token = token }
        byID[t[1]] = out[i]
    end
    lists[token] = out
    return out
end

-- A class's specs in the game's order: { id, name, icon, token } each.
function Spec.List(token)
    if lists[token] then return lists[token] end
    if not DUI.IS_RETAIL then return trees(token) end
    local S = C_SpecializationInfo
    local count = type(S) == "table" and S.GetNumSpecializationsForClassID
    local info, classID = _G.GetSpecializationInfoForClassID, DUI.Gradients.CLASS_IDS[token]
    if not classID or type(count) ~= "function" or type(info) ~= "function" then return {} end
    local out = {}
    for i = 1, count(classID) or 0 do
        local id, name, _, icon = info(classID, i)
        if type(id) == "number" and type(name) == "string" then
            out[#out + 1] = { id = id, name = name, icon = icon, token = token }
        end
    end
    -- Empty while the client is still loading: asked again next time.
    if #out == 0 then return out end
    lists[token] = out
    for _, s in ipairs(out) do byID[s.id] = s end
    return out
end

function Spec.Info(id)
    if not byID[id] then
        for _, token in ipairs(UF.ICON_CLASSES) do Spec.List(token) end
    end
    return byID[id]
end

-- ---------------------------------------------------------------------
-- Whose spec is what
-- ---------------------------------------------------------------------

local known, count = {}, 0   -- guid -> { id, at, tries }

local function own()
    local S = C_SpecializationInfo
    if type(S) ~= "table" or type(S.GetSpecialization) ~= "function" or type(S.GetSpecializationInfo) ~= "function" then return nil end
    local index = S.GetSpecialization()
    if type(index) ~= "number" or index < 1 then return nil end
    local id = S.GetSpecializationInfo(index)
    return id
end

-- The tooltip's line is the spec and the class and nothing else, in the order
-- the language has, so a guild or a title with both words in it doesn't count.
local function fromTooltip(unit, token)
    local get = C_TooltipInfo and C_TooltipInfo.GetUnit
    local class = plain((UnitClass(unit)))
    if type(get) ~= "function" or type(class) ~= "string" or class == "" then return nil end
    -- Refused for some units in a PvP match.
    local ok, data = pcall(get, unit)
    if not ok or isSecret(data) or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for i = 2, #data.lines do
        local line = plain(data.lines[i])
        local text = type(line) == "table" and plain(line.leftText)
        if type(text) == "string" and text:find(class, 1, true) then
            for _, s in ipairs(Spec.List(token)) do
                if text:find(s.name, 1, true) and #text <= #s.name + #class + 4 then return s.id end
            end
        end
    end
    return nil
end

local function fromInspect(unit)
    local get = C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization
    local id = type(get) == "function" and plain(get(unit)) or nil
    return type(id) == "number" and id > 0 and id or nil
end

local function redraw(guid)
    ns.RedrawPortraits(function(f) return plain(UnitGUID(f.unitToken)) == guid end)
    DUI.Fire("PlayerSpec", guid)
end

-- Forever: the class's tree with the most points, or nil with none ahead.
local function treeOf(data, token)
    local s = data and data.top and Spec.List(token)[data.top]
    return s and s.id or nil
end

-- Your own, kept until your talents change: reading them goes through every
-- talent you have. false = no tree is ahead.
local mine
local function ownTree(token)
    if mine == nil then mine = treeOf(DUI.Specs.Of("player"), token) or false end
    return mine or nil
end

-- The spec's id, or nil when it isn't known. token is the unit's class.
function Spec.Of(unit, token)
    if not DUI.IS_RETAIL then
        if DUI.Specs.IsYou(unit) then return ownTree(token) end
        return treeOf(DUI.Specs.Of(unit), token)
    end
    local id
    if plain(UnitIsUnit(unit, "player")) == true then
        id = own()
    else
        local guid = plain(UnitGUID(unit))
        if type(guid) ~= "string" or not guid:find("^Player%-") then return nil end
        local e, now = known[guid], GetTime()
        if e and now - e.at < (e.id and Spec.FRESH or Spec.MISS) then
            id = e.id
        elseif e and not e.id and e.tries >= Spec.TRIES then
            return nil
        else
            if not e then
                if count >= Spec.KEEP then known, count = {}, 0 end
                e = { tries = 0 }
                known[guid], count = e, count + 1
            end
            e.id, e.at = fromTooltip(unit, token) or fromInspect(unit) or e.id, now
            id = e.id
            if not id then
                e.tries = e.tries + 1
                -- The server may not have told the client yet.
                if e.tries < Spec.TRIES then
                    C_Timer.After(Spec.MISS, function()
                        e.at = -Spec.MISS   -- due, however the frame's clock rounds
                        redraw(guid)
                    end)
                end
            end
        end
    end
    -- A character too low for a spec has a placeholder one.
    local info = id and Spec.Info(id)
    return info and info.token == token and id or nil
end

-- The same for a player there's only a guid of (a meter's row, a guild member):
-- what was seen of them, or a look at them when they are near.
function Spec.OfGuid(guid, token)
    if guid == plain(UnitGUID("player")) then return Spec.Of("player", token) end
    if not DUI.IS_RETAIL then return treeOf(DUI.Specs.ByGUID(guid), token) end
    local unit = plain(UnitTokenFromGUID(guid))
    if type(unit) == "string" then return Spec.Of(unit, token) end
    local info = known[guid] and Spec.Info(known[guid].id)
    return info and info.token == token and info.id or nil
end

local function changed(guid)
    if known[guid] then
        known[guid] = nil
        count = count - 1
    end
    redraw(guid)
end

if DUI.IS_RETAIL then
    DUI.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", function(_, unit)
        if isSecret(unit) or type(unit) ~= "string" then return end
        local guid = plain(UnitGUID(unit))
        if type(guid) ~= "string" then return end
        changed(guid)
        -- Their tooltip can still have the old spec at this moment.
        if known[guid] then C_Timer.After(1, function() changed(guid) end) end
    end)
    -- Your own can come a moment after the loading screen.
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        C_Timer.After(1, function() redraw(plain(UnitGUID("player"))) end)
    end)
    DUI.RegisterEvent("INSPECT_READY", function(_, guid)
        if not isSecret(guid) and known[guid] then changed(guid) end
    end)
else
    local function yours()
        mine = nil
        local guid = plain(UnitGUID("player"))
        if type(guid) == "string" then redraw(guid) end
    end
    for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED" }) do DUI.RegisterEvent(event, yours) end
    -- Your talents can come a moment after the loading screen.
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, yours) end)
    DUI.On("SpecKnown", function(guid)
        if guid == plain(UnitGUID("player")) then mine = nil end
        redraw(guid)
    end)
end

-- Forever: your target and party are looked up while any class can show a spec.
function Spec.Watch(p)
    if DUI.IS_RETAIL then return end
    local on = false
    for _, token in ipairs(UF.ICON_CLASSES) do
        on = on or UF.SpecMatters(token, p.icons, p.classIcons, p.specIcons)
    end
    DUI.Specs.Use("portraits", on)
end

-- ---------------------------------------------------------------------
-- The icon sets with a picture per spec
-- ---------------------------------------------------------------------

-- Daylight UI's own art per spec: [spec id] = a file in Media, and the same
-- name in the bare folder without its circle. A spec without art shows its
-- class icon.
UF.SPEC_ART = {}
for id, name in pairs({
    [71] = "warrior-arms", [72] = "warrior-fury", [73] = "warrior-protection",
    [65] = "paladin-holy", [66] = "paladin-protection", [70] = "paladin-retribution",
    [253] = "hunter-beastmastery", [254] = "hunter-marksmanship", [255] = "hunter-survival",
    [259] = "rogue-assassination", [260] = DUI.ForGame("rogue-combat", "rogue-outlaw"), [261] = "rogue-subtlety",
    [256] = "priest-discipline", [257] = "priest-holy", [258] = "priest-shadow",
    [262] = "shaman-elemental", [263] = "shaman-enhancement", [264] = "shaman-restoration",
    [62] = "mage-arcane", [63] = "mage-fire", [64] = "mage-frost",
    [265] = "warlock-affliction", [266] = "warlock-demonology", [267] = "warlock-destruction",
    [102] = "druid-balance", [103] = "druid-feral", [104] = "druid-guardian", [105] = "druid-restoration",
}) do UF.SPEC_ART[id] = "class\\spec\\" .. name .. ".tga" end
if DUI.IS_RETAIL then
    for id, name in pairs({
        [250] = "deathknight-blood", [251] = "deathknight-frost", [252] = "deathknight-unholy",
        [268] = "monk-brewmaster", [270] = "monk-mistweaver", [269] = "monk-windwalker",
        [577] = "demonhunter-havoc", [581] = "demonhunter-vengeance", [1480] = "demonhunter-devourer",
        [1467] = "evoker-devastation", [1468] = "evoker-preservation", [1473] = "evoker-augmentation",
    }) do UF.SPEC_ART[id] = "class\\spec\\" .. name .. ".tga" end
end

-- A second picture a spec can pick. Forever's Feral tree is cat and bear in
-- one, so it can wear retail's Guardian. Saved as "<set>:<id>".
UF.SPEC_ALSO = DUI.ForGame({ [103] = { id = 104, name = L["Bear"], token = "DRUID" } }, {})

local SHEET_SIDE = 8

-- Each set: class = the set someone wears when their spec isn't known, and art
-- = the picture for a spec: file, left, right, top, bottom.
UF.SPEC_STYLES = {
    gamespec = { class = "game", square = true, art = function(s)
        local c = DUI.Style.ICON_CROP
        return s.icon, c[1], c[2], c[3], c[4]
    end },
    daylightspec = { class = "daylight", art = function(s)
        local file = UF.SPEC_ART[s.id]
        if file then return DUI.MEDIA .. file, 0, 1, 0, 1 end
    end },
    daylightspecbare = { class = "daylightbare", art = function(s)
        local file = UF.SPEC_ART[s.id]
        if file then return DUI.MEDIA .. "class\\spec\\bare\\" .. file:match("[^\\]+$"), 0, 1, 0, 1 end
    end },
    fabledspec = { class = "fabled", art = function(s)
        local cell, pack = UF.ICON_SPECS[s.id], UF.IconPack()
        if not cell or pack ~= UF.ICON_PACKS[1] then return nil end
        local i = cell[1] - 1
        local x, y = (i % SHEET_SIDE) / SHEET_SIDE, math.floor(i / SHEET_SIDE) / SHEET_SIDE
        return "Interface\\AddOns\\" .. pack .. "\\Media\\Spec\\fabledspecializations.tga", x, x + 1 / SHEET_SIDE, y, y + 1 / SHEET_SIDE
    end },
}

-- A plugin's set with spec pictures (DaylightUI.API's AddClassIcons) is saved as
-- "spec:<plugin>:<key>", so the same set can also be worn for its class icons.
-- That stays a spec set while its plugin is off, and shows Daylight UI's icons.
function UF.PluginSpecKey(style)
    return type(style) == "string" and style:match("^spec:(.+:.+)$") or nil
end

local pluginStyles = {}
local function pluginStyle(style, key)
    local made = pluginStyles[style]
    if not made then
        made = { class = key, art = function(s)
            local set = UF.PluginIconSet(key)
            local art = set and set.specs[s.id]
            if art then return art[1], art[2], art[3], art[4], art[5] end
            if not (set and set.icons[s.token]) then return UF.SPEC_STYLES.daylightspec.art(s) end
        end }
        pluginStyles[style] = made
    end
    return made
end

-- A style key as its spec set and the spec in it, nil without one: "gamespec",
-- "gamespec:71", "spec:Cats:cats", "spec:Cats:cats:71". Nil for a class set.
local function readStyle(style)
    if type(style) ~= "string" then return nil end
    local set = UF.SPEC_STYLES[style]
    if set then return set end
    local kind, id = style:match("^(%a+):(%d+)$")
    if kind then return UF.SPEC_STYLES[kind], tonumber(id) end
    local key = UF.PluginSpecKey(style)
    if not key then return nil end
    -- A plugin's own key can end in a number too.
    local left, spec = style:match("^(spec:.+:.+):(%d+)$")
    if left and not UF.PluginIconSet(key) then return pluginStyle(left, UF.PluginSpecKey(left)), tonumber(spec) end
    return pluginStyle(style, key)
end

-- The set with a picture per spec for a style key, or nil for any other key.
function UF.SpecSet(style)
    local set, id = readStyle(style)
    return not id and set or nil
end

-- The sets with a picture per spec there are to pick from now. They stand
-- apart from the class sets (UF.IconStyleChoices): showing the spec or the
-- class is one choice, whose pictures is another.
function UF.SpecStyleChoices()
    local out = { "daylightspec", "daylightspecbare", "gamespec" }
    if UF.IconPack() == UF.ICON_PACKS[1] then out[#out + 1] = "fabledspec" end
    for _, s in ipairs(UF.PluginIconSets()) do
        if next(s.specs) then out[#out + 1] = "spec:" .. s.key end
    end
    return out
end

local SPEC_TWIN = { daylight = "daylightspec", daylightbare = "daylightspecbare", game = "gamespec" }

-- The set with the same look for the other choice: a class set's for specs, or
-- a spec set's for classes.
function UF.SpecTwin(style)
    local set = UF.SpecSet(style)
    if set then
        local plugin = UF.PluginIconSet(set.class)
        return plugin and not next(plugin.icons) and "daylight" or set.class
    end
    local plugin = UF.PluginIconSet(style)
    local want = SPEC_TWIN[style] or plugin and "spec:" .. style or "fabledspec"
    for _, key in ipairs(UF.SpecStyleChoices()) do
        if key == want then return key end
    end
    return "daylightspec"
end

-- A style key with a spec in it ("gamespec:71") as its picture, or nil and the
-- set to show the class from.
function UF.SpecArt(token, style)
    local set, id = readStyle(style)
    if not set then return nil, nil end
    local s = id and Spec.Info(id)
    if id and not s then
        for _, also in pairs(UF.SPEC_ALSO) do if also.id == id then s = also end end
    end
    if s and s.token == token then
        local file, l, r, t, b = set.art(s)
        if file then return file, l, r, t, b end
    end
    return nil, set.class
end

local function pickIn(picks, key)
    local p = type(picks) == "table" and picks[key]
    return type(p) == "string" and p ~= "" and p or nil
end

-- What a spec (nil = not known) wears: its own pick, its class's, then the set
-- everyone wears. StyleFor puts the spec inside the key, since icon plugins wrap
-- UF.ClassIcon and only pass the class, the set and the class picks on.
function UF.PickFor(token, spec, style, classPicks, specPicks)
    return spec and pickIn(specPicks, tostring(spec)) or pickIn(classPicks, token) or style
end

function UF.StyleFor(token, spec, style, classPicks, specPicks)
    local pick = UF.PickFor(token, spec, style, classPicks, specPicks)
    if spec and UF.SpecSet(pick) then return pick .. ":" .. spec end
    return pick
end

-- A set of square pictures, which need the round mask in a ring.
function UF.SquareIcon(style)
    local set, id = readStyle(style)
    return set ~= nil and id ~= nil and set.square == true
end

-- Whether anyone of this class can look different by spec.
function UF.SpecMatters(token, style, classPicks, specPicks)
    if #Spec.List(token) == 0 then return false end
    if UF.SpecSet(pickIn(classPicks, token) or style) then return true end
    if type(specPicks) ~= "table" or not next(specPicks) then return false end
    for _, s in ipairs(Spec.List(token)) do
        if pickIn(specPicks, tostring(s.id)) then return true end
    end
    return false
end

-- A player's icon on frame f: file, left, right, top, bottom, and whether it
-- is a square picture that needs the round mask. sample = a test mode person.
function UF.PortraitIcon(f, unit, token, sample)
    local spec
    if UF.SpecMatters(token, f.iconStyle, f.classIcons, f.specIcons) then
        if sample then
            local first = Spec.List(token)[1]
            spec = sample.spec or first and first.id
        else
            spec = Spec.Of(unit, token)
        end
    end
    local style = UF.StyleFor(token, spec, f.iconStyle, f.classIcons, f.specIcons)
    local file, l, r, t, b = UF.ClassIcon(token, style)
    return file, l, r, t, b, UF.SquareIcon(style)
end

-- For the meters, chat, windows and plates: a player's icon as Portrait Icons
-- has it. who = their spec's id, a unit, a guid, "sample" (a made-up player:
-- the class's first spec) or nil for the class alone.
-- icon = the game's own icon for their spec where it gives one, secret or not:
-- drawn when the class shows specs and which one it is can't be told. Not on
-- Forever, which has no specs to give an icon of. Returns
-- file, left, right, top, bottom, and true for a square picture.
function DUI.ClassIcon(token, who, icon)
    if isSecret(token) or type(token) ~= "string" then return nil end
    local all, classes = DUI:Get("UnitFrames", "portraits.icons"), DUI:Get("UnitFrames", "portraits.classIcons")
    local specs = DUI:Get("UnitFrames", "portraits.specIcons")
    if not UF.SpecMatters(token, all, classes, specs) then
        return UF.ClassIcon(token, all, classes)
    end
    local spec
    if isSecret(who) then
        spec = nil
    elseif type(who) == "number" then
        local info = Spec.Info(who)
        spec = info and info.token == token and who or nil
    elseif who == "sample" then
        local first = Spec.List(token)[1]
        spec = first and first.id
    elseif type(who) == "string" then
        if who:find("^Player%-") then spec = Spec.OfGuid(who, token) else spec = Spec.Of(who, token) end
    end
    if DUI.IS_RETAIL and not spec and UF.SpecSet(UF.PickFor(token, nil, all, classes))
        and (isSecret(icon) or type(icon) == "number" and icon > 0) then
        local c = DUI.Style.ICON_CROP
        return icon, c[1], c[2], c[3], c[4], true
    end
    local style = UF.StyleFor(token, spec, all, classes, specs)
    local file, l, r, t, b = UF.ClassIcon(token, style)
    return file, l, r, t, b, UF.SquareIcon(style)
end

-- A class's spec by its name in the game's language (the group finder has only that).
function DUI.SpecByName(token, name)
    if isSecret(token) or isSecret(name) or type(token) ~= "string" or type(name) ~= "string" then return nil end
    for _, s in ipairs(Spec.List(token)) do
        if s.name == name then return s.id end
    end
end

-- An arena opponent's class and spec are secret, but the game hands out their
-- spec's icon to draw. Only for the game's own spec icons: a secret spec can't
-- pick a file.
function UF.ArenaSpecIcon(f, unit)
    if not DUI.IS_RETAIL or f.iconStyle ~= "gamespec" or type(unit) ~= "string" then return nil end
    local i = tonumber(string.match(unit, "^arena(%d)$"))
    local get = i and _G.UnitFrameUtil and _G.UnitFrameUtil.GetArenaOpponentSpecDisplayInfo
    local info = type(get) == "function" and get(i)
    if type(info) ~= "table" or not isSecret(info.hasSpec) and not info.hasSpec then return nil end
    return info.specIcon
end

-- Your own spec's id.
function Spec.Yours()
    local _, token = UnitClass("player")
    return type(token) == "string" and Spec.Of("player", token) or nil
end
DUI.MySpec = Spec.Yours
