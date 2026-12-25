-- Which talent spec a player is in, on retail, for portraits that show it, and
-- the icon sets that have a picture per spec.
--
-- Your own spec the client knows. Someone else's is on the game's tooltip for
-- them ("Frost Mage"), with no inspect needed. Reading a tooltip builds a big
-- table, so it is only done while a spec's icon is worn somewhere, and the
-- answer is remembered for that player.

local _, ns = ...
local DUI = DaylightUI
local UF = ns.UF
local isSecret = DUI.IsSecret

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

-- A class's specs in the game's order: { id, name, icon, token } each.
function Spec.List(token)
    if lists[token] then return lists[token] end
    local S = C_SpecializationInfo
    local count = type(S) == "table" and S.GetNumSpecializationsForClassID
    local info, classID = _G.GetSpecializationInfoForClassID, DUI.Gradients.CLASS_IDS[token]
    if not DUI.IS_RETAIL or not classID or type(count) ~= "function" or type(info) ~= "function" then return {} end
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

-- The spec's id, or nil when it isn't known. token is the unit's class.
function Spec.Of(unit, token)
    if not DUI.IS_RETAIL then return nil end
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
    if not DUI.IS_RETAIL then return nil end
    if guid == plain(UnitGUID("player")) then return Spec.Of("player", token) end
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
end

-- ---------------------------------------------------------------------
-- The icon sets with a picture per spec
-- ---------------------------------------------------------------------

-- Daylight UI's own art per spec: [spec id] = a file in Media. The set is
-- offered once there is one, and a spec without art shows its class icon.
UF.SPEC_ART = {}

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
    fabledspec = { class = "fabled", art = function(s)
        local cell, pack = UF.ICON_SPECS[s.id], UF.IconPack()
        if not cell or pack ~= UF.ICON_PACKS[1] then return nil end
        local i = cell[1] - 1
        local x, y = (i % SHEET_SIDE) / SHEET_SIDE, math.floor(i / SHEET_SIDE) / SHEET_SIDE
        return "Interface\\AddOns\\" .. pack .. "\\Media\\Spec\\fabledspecializations.tga", x, x + 1 / SHEET_SIDE, y, y + 1 / SHEET_SIDE
    end },
}

-- The sets with a picture per spec there are to pick from now. They stand
-- apart from the class sets (UF.IconStyleChoices): showing the spec or the
-- class is one choice, whose pictures is another.
function UF.SpecStyleChoices()
    local out = {}
    if not DUI.IS_RETAIL then return out end
    out[1] = "gamespec"
    if next(UF.SPEC_ART) then out[#out + 1] = "daylightspec" end
    if UF.IconPack() == UF.ICON_PACKS[1] then out[#out + 1] = "fabledspec" end
    return out
end

-- The set with the same look for the other choice: a class set's for specs, or
-- a spec set's for classes.
function UF.SpecTwin(style)
    local set = UF.SPEC_STYLES[style]
    if set then return set.class end
    local want = UF.ICON_BUILT_IN[style] and (style == "game" and "gamespec" or "daylightspec") or "fabledspec"
    for _, key in ipairs(UF.SpecStyleChoices()) do
        if key == want then return key end
    end
    return "gamespec"
end

-- A style key with a spec in it ("gamespec:71") as its picture, or nil and the
-- set to show the class from.
function UF.SpecArt(token, style)
    local kind, id = string.match(type(style) == "string" and style or "", "^(%a+):?(%d*)$")
    local set = kind and UF.SPEC_STYLES[kind]
    if not set then return nil, nil end
    local s = id ~= "" and Spec.Info(tonumber(id))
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
    if spec and UF.SPEC_STYLES[pick] then return pick .. ":" .. spec end
    return pick
end

-- A set of square pictures, which need the round mask in a ring.
function UF.SquareIcon(style)
    local set = UF.SPEC_STYLES[string.match(type(style) == "string" and style or "", "^(%a+):%d+$") or ""]
    return set ~= nil and set.square == true
end

-- Whether anyone of this class can look different by spec.
function UF.SpecMatters(token, style, classPicks, specPicks)
    if not DUI.IS_RETAIL or #Spec.List(token) == 0 then return false end
    if UF.SPEC_STYLES[pickIn(classPicks, token) or style] then return true end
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
-- drawn when the class shows specs and which one it is can't be told. Returns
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
    if not spec and UF.SPEC_STYLES[UF.PickFor(token, nil, all, classes)]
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
