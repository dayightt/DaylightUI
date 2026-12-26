-- The rich card for a player: a banner in their class light (icon, first and
-- last name, level at the right, spec and race tags), their guild, where a
-- group member is, item level and target, their health and power, and a
-- friendly player's buffs out of combat.

local _, ns = ...
local DUI = DaylightUI
local Style = DUI.Style
local isSecret = DUI.IsSecret
local L = DUI.L

local Players = {}
ns.RichPlayers = Players

Players.ICON = 38
Players.ICON_INSET = 2
Players.AFTER_BANNER = 16 -- the banner's own room under it, then the rows
Players.BEFORE_BARS = 12
Players.BAR_GAP = 3
Players.FACTION_COLORS = { Alliance = { 0.50, 0.72, 1.00 }, Horde = { 1.00, 0.52, 0.48 } }

local function plain(v)
    if isSecret(v) then return nil end
    return v
end

function Players.Is(unit) return plain(UnitIsPlayer(unit)) == true end

-- The class's icon: the unit frames' pick when that module is on, else
-- Daylight UI's own.
function Players.Icon(token, unit)
    if type(DUI.ClassIcon) == "function" then
        local file, l, r, t, b = DUI.ClassIcon(token, unit)
        if file then return file, { l or 0, r or 1, t or 0, b or 1 } end
    end
    return DUI.MEDIA .. "class\\" .. string.lower(token) .. ".tga", { 0, 1, 0, 1 }
end

-- Retail's tooltip has a line with a player's spec and class ("Arms Warrior"),
-- for anyone, with no inspect. Returns the spec's id and name. The class must be
-- in the line too: a quest or a guild can have a spec's word in its name.
function Players.SpecFromLines(unit, data, n, lines)
    if not DUI.IS_RETAIL or not lines or n < 2 then return nil end
    local count = C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID
    local info = _G.GetSpecializationInfoForClassID
    local rawClass, _, rawID = UnitClass(unit)
    local class, classID = plain(rawClass), plain(rawID)
    if type(count) ~= "function" or type(info) ~= "function" or type(class) ~= "string" or class == ""
        or type(classID) ~= "number" then return nil end
    local sex = plain(UnitSex(unit))
    for i = 2, ns.Rich.Own(data, n) do
        local text = lines[i] and plain(lines[i].left)
        if type(text) == "string" and text:find(class, 1, true) then
            for k = 1, count(classID) or 0 do
                local id, name = info(classID, k, sex)
                if type(name) == "string" and name ~= "" and text:find(name, 1, true) then return id, name end
            end
        end
    end
    return nil
end

-- The spec the client knows without the tooltip's words: your own, or someone's
-- after an inspect (never asked for here).
function Players.KnownSpec(unit)
    local CS = C_SpecializationInfo
    if not CS then return nil end
    local id, name
    if plain(UnitIsUnit(unit, "player")) == true then
        if not DUI.IS_RETAIL or type(CS.GetSpecialization) ~= "function"
            or type(CS.GetSpecializationInfo) ~= "function" then return nil end
        local index = CS.GetSpecialization()
        if type(index) ~= "number" or index < 1 then return nil end
        id, name = CS.GetSpecializationInfo(index)
    elseif type(CS.GetInspectSpecialization) == "function" and type(_G.GetSpecializationInfoByID) == "function" then
        id = plain(CS.GetInspectSpecialization(unit))
        if type(id) ~= "number" or id < 1 then return nil end
        name = select(2, _G.GetSpecializationInfoByID(id))
    end
    name = plain(name)
    if type(name) == "string" and name ~= "" then return id, name end
    return nil
end

-- Their spec's name with the spec's color, else their class's name. On Forever
-- the spec and class together ("Fury Warrior"), in the class color.
function Players.SpecOrClass(unit, data, n, lines)
    local both = ns.TipSpecs.NameOf(unit)
    if both then return both end
    local id, name = Players.SpecFromLines(unit, data, n, lines)
    if not name then id, name = Players.KnownSpec(unit) end
    if name then return name, Style.SpecColor(id) end
    return plain((UnitClass(unit)))
end

-- Their item level, only when the game already has it (yours, or someone's
-- after an inspect).
function Players.ItemLevel(unit)
    local v
    local seen = ns.TipSpecs.Of(unit)
    if seen and seen.level then return seen.level end
    if plain(UnitIsUnit(unit, "player")) == true then
        if type(_G.GetAverageItemLevel) == "function" then
            local overall, equipped = _G.GetAverageItemLevel()
            v = plain(equipped) or plain(overall)
        end
    elseif C_PaperDollInfo and type(C_PaperDollInfo.GetInspectItemLevel) == "function" then
        v = plain(C_PaperDollInfo.GetInspectItemLevel(unit))
    end
    if type(v) == "number" and v > 0 then return math.floor(v) end
    return nil
end

-- The class's pair as { dark, light } and its plain color.
function Players.ClassPair(unit)
    local G = DUI.Gradients
    if not G then return nil end
    local lo, hi = G.PaintRGB(G.KeyFor(unit))
    if type(lo) ~= "table" or type(hi) ~= "table" then return nil end
    return { lo, hi }
end

local function hexOf(c) return DUI.Win.Parts.Hex(c) end

-- The name in the tooltip's name style as one title. When it starts with the
-- whole first name, the first name is white and the rest tan.
function Players.Title(unit)
    local first = plain(UnitName(unit))
    local full = plain(DUI.UnitName(unit, "tooltip"))
    if type(first) ~= "string" then return full end
    if type(full) ~= "string" then return first end
    if #full > #first and full:sub(1, #first + 1) == first .. " " then
        local last = full:sub(#first + 2)
        if last ~= "" then return first .. " " .. hexOf(Style.INK.LABEL) .. last .. "|r" end
    end
    return full
end

local function rgb(r, g, b) return { r, g, b } end

-- Who a unit is targeting, as { name, color }: "You" in WARN, anyone else in
-- their class or reaction color. Nil when nothing, or when it's hidden.
function Players.Target(unit)
    local target = unit .. "target"
    if plain(UnitExists(target)) ~= true then return nil end
    local name = plain(DUI.UnitName(target, "tooltip"))
    if type(name) ~= "string" then return nil end
    if plain(UnitIsUnit(target, "player")) == true then return { L["You"], Style.INK.WARN } end
    local r, g, b = ns.Tooltip.UnitColor(target)
    return { name, r and rgb(r, g, b) or Style.INK.VALUE }
end

-- The card's pieces under the banner, for Rich/Layout.lua: what each holds
-- and how it draws.
local function pieces(p, unit)
    local Panel, Tip, Layout = ns.RichPanel, ns.Tooltip, ns.RichLayout
    local cfg = Tip.Config()
    local out = {}
    local guild, rank = Tip.GuildOf(unit)
    out.guild = { has = guild ~= nil, draw = function()
        local value = guild
        if cfg.guildRank and rank then value = guild .. " " .. hexOf(Style.INK.LABEL) .. "· " .. rank .. "|r" end
        Panel.Row(p, GUILD or L["Guild"], value, Style.INK.TEXT)
    end }
    local zone = Tip.ZoneOf(unit)
    out.zone = { has = zone ~= nil, draw = function() Panel.Row(p, ZONE or L["Zone"], zone, Style.INK.TEXT) end }
    local level = Players.ItemLevel(unit)
    out.ilvl = { has = level ~= nil, draw = function()
        Panel.Row(p, L["Item level"], tostring(level), rgb(Style.Accent()))
    end }
    local target = Layout.Shown("player", "target") and Players.Target(unit) or nil
    out.target = { has = target ~= nil, draw = function() Panel.Row(p, L["Targeting"], target[1], target[2]) end }
    local talents = ns.TipSpecs.Of(unit)
    out.talents = { has = talents ~= nil and talents.points ~= nil, draw = function()
        Panel.Row(p, TALENTS or L["Talents"], ns.TipSpecs.Points(talents), Style.INK.TEXT)
    end }
    out.health = { has = true, draw = function() Panel.Bar(p, { unit = unit, health = true, h = 7 }) end }
    local _, power = UnitPowerType(unit)
    power = plain(power)
    out.power = { has = type(power) == "string", draw = function()
        local r, g, b = Style.PowerColor(power)
        local lo, hi = DUI.Gradients.PairFrom({ r, g, b })
        Panel.Bar(p, { unit = unit, power = true, h = 4, pair = { lo, hi } })
    end }
    local icons, count
    if cfg.buffs and not InCombatLockdown() and plain(UnitIsFriend("player", unit)) == true then
        icons, count = Tip.BuffList(unit)
    end
    out.buffs = { has = icons ~= nil, draw = function() Panel.Icons(p, icons, count) end }
    out.addons = ns.RichForeign.Part(p, "player")
    return out
end

-- Builds the card. data: the unit's tooltip data (its own lines come first
-- in the tooltip; anything after them is another addon's, in p.foreign).
function Players.Card(p, tip, unit, data, n, lines)
    local Panel = ns.RichPanel
    local Wants = Panel.Wants
    local cfg = ns.Tooltip.Config()
    local token = plain((select(2, UnitClass(unit))))
    local pair = Players.ClassPair(unit)
    local light = pair and { pair[2], pair[1] } or nil
    Panel.Begin(p, "unit", light)
    -- A name the game hides (a PvP match) is still drawn: the header only shows it.
    local title = Players.Title(unit) or (lines[1] and lines[1].left) or DUI.UnitName(unit, "tooltip") or ""
    local cr, cg, cb
    if token then cr, cg, cb = Style.ClassColor(token) end
    local tags, Tag = {}, ns.RichItems.Tag
    local spec, specInk
    if Wants("tags.player.class") then spec, specInk = Players.SpecOrClass(unit, data, n, lines) end
    if spec then tags[#tags + 1] = Tag(spec, specInk or cr and rgb(cr, cg, cb) or Style.INK.TEXT) end
    -- The level sits big at the right of the name, the same spot as on a
    -- creature's card, in the same colors (RichWorld.Level).
    local lv, lvInk
    if Wants("headerLevel") then lv, lvInk = ns.RichWorld.Level(unit) end
    -- The race in its faction's color: the other side reads at a glance.
    local race = Wants("tags.player.race") and plain((UnitRace(unit))) or nil
    if type(race) == "string" then
        local faction = plain((UnitFactionGroup(unit)))
        tags[#tags + 1] = Tag(race, Players.FACTION_COLORS[faction] or Style.INK.TEXT)
    end
    local icon, coords
    if token and not (cfg and cfg.portraits == false) then icon, coords = Players.Icon(token, unit) end
    Panel.Header(p, { icon = icon, iconCoords = coords, iconSize = Players.ICON, iconInset = Players.ICON_INSET,
        iconTile = icon and pair or nil, title = title, tags = tags, wash = cr and rgb(cr, cg, cb) or nil,
        right = lv, rightColor = lvInk, rightSize = Style.SIZE.title })
    -- The same room under the banner with or without rows: without it the
    -- health sat right on the banner, inside its wash.
    Panel.Gap(p, Players.AFTER_BANNER)
    if not ns.RichLayout.Run(p, "player", pieces(p, unit)) then ns.RichLayout.DropGap(p) end
    Panel.Finish(p)
end
