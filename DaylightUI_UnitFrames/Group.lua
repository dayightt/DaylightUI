-- Group frames: a party or raid shown as buttons that a secure group header
-- creates, sorts and places by itself, even in combat (using bare buttons made
-- ahead, see Group:MakeAhead). One Group object per group: a plain holder that
-- carries the position and mover, the header attached to it, and plain sample
-- buttons for test mode. The raid makes one (Raid.lua) and the party another
-- (Party.lua), each saying what its buttons are made of and which settings it
-- reads. Every button is set up by the same builder as the other frames, the
-- first time it gets a member.

local _, ns = ...
local DUI = DaylightUI
local UF, Style, Pixel = ns.UF, DUI.Style, DUI.Pixel
local GP = ns.GroupParts

local Group = {}
Group.__index = Group
ns.Group = Group

Group.PER_GROUP = 5
Group.all = {}   -- every group created, in creation order

Group.ROLE_ORDER = "TANK,HEALER,DAMAGER,NONE"

-- For a header's visibility driver. [group] and [group:raid] keep the value
-- they had when combat began, so a group joined mid-fight reads as solo until
-- it ends, while unit tokens follow the roster right away. raid1 only exists in
-- a raid, party1 only with someone else in the party, and [group] holds for a
-- group of one.
Group.IN_RAID = "[@raid1,exists]"
Group.IN_PARTY = "[@party1,exists][group]"

-- Sorting (sortBy): anything other than "group" lists members in one order.
Group.SORT_ATTRS = {
    role  = { groupBy = "ASSIGNEDROLE", groupingOrder = Group.ROLE_ORDER, sortMethod = "INDEX" },
    class = { groupBy = "CLASS", sortMethod = "INDEX",
              groupingOrder = "WARRIOR,PALADIN,DEATHKNIGHT,DRUID,MONK,DEMONHUNTER,EVOKER,SHAMAN,ROGUE,HUNTER,MAGE,WARLOCK,PRIEST" },
    name  = { sortMethod = "NAME" },
}
-- "Group, then role" (raid only): one header per raid group, each sorted by
-- role. A single header using it (the party, one group) just sorts by role.
Group.SORT_ATTRS.grouprole = Group.SORT_ATTRS.role
-- Roster order, never grouped: the raid's pets (RaidPets.lua). No option offers it.
Group.SORT_ATTRS.index = { sortMethod = "INDEX" }

Group.SAMPLE_DISPEL_ICON = "Interface\\Icons\\Spell_Shadow_CurseOfTounges"

-- The header's size snippet runs in its secure environment, then hands the new
-- button's name back to Lua to be set up.
local INIT = [[
    local header = self:GetParent()
    self:SetWidth(header:GetAttribute("unitWidth"))
    self:SetHeight(header:GetAttribute("unitHeight"))
    self:SetAttribute("*type1", "target")
    self:SetAttribute("*type2", "togglemenu")
    local clickcast = header:GetFrameRef("clickcast_header")
    if clickcast then
        clickcast:SetAttribute("clickcast_button", self)
        clickcast:RunAttribute("clickcast_register")
    end
    header:CallMethod("initialConfigFunction", self:GetName())
]]

-- opts (what makes one group differ from another):
--   key            "raid" or "party": its settings table and mover ("unitframes." .. key)
--   name           global name stem: <name>Holder, <name>Header
--   spec           what its buttons are made of (UF.Build)
--   maxCount       the most members it ever shows (raid 40, party 5)
--   attrs          the header's fixed attributes ({ showRaid = true, ... })
--   config()       -> cfg, text, db: the settings in use (nil before login)
--   count(cfg)     -> how many members the holder makes room for now
--   previewCount(cfg) -> how many samples test mode shows
--   visibility(cfg)   -> the header's state-driver condition while it's on
--   solo(cfg)      -> optional: the header's showSolo (you alone, out of a group)
--   sampleFor(i, cfg) -> sample member i for test mode
--   sampleUnit(i)  -> the unit a sample button stands for
-- Optional:
--   hideInTest()      -> true keeps its samples hidden in this test mode
--   hideHeaderInTest  true: the real buttons go see-through while previewing
--   dress(b)          extra parts for a new button (and for each sample)
--   auraGroups        true: each button gets the aura groups (AuraGroups.lua) as b.auraSet
--   showSample(b, i, cfg) / hideSample(b)  those parts' test-mode samples
--   layoutButton(b)   extra parts laid out with each real button (the party's pets)
--   isOn(cfg)         -> is it switched on (default cfg.enabled; the raid: its 10-player switch)
--   groupHeaders      n: also make a header per raid group 1..n, for "Group, then role"
--   template          the header's template (default SecureGroupHeaderTemplate; the raid's pets use the game's pet header)
--   plain             true: its buttons get no dispel icon, tint, glow or private aura slots
--   scaleKey          the mover whose size the holder takes (default its own)
--   previewOf         another group whose test mode and reveal it shows with
--   previewMax        the most samples it ever shows (default maxCount)
--   unitChanged(b, unit)  told a button's new unit before it's redrawn
--   fullSample(cfg)   the options page's one sample (b.fullSample)
function Group.New(opts)
    local g = setmetatable({ opts = opts, key = opts.key, buttons = {}, bare = {}, headers = {} }, Group)
    Group.all[#Group.all + 1] = g
    return g
end

-- Every set-up button of every group, party and raid alike:
--   for _, b in Group.Buttons() do ... end
-- Stateless, so the range ticker and fight passes make no new closure per
-- walk. The loop's first value packs the group and button numbers together.
local SPAN = 4096
local function nextButton(_, at)
    local gi, bi = math.floor(at / SPAN), at % SPAN
    while Group.all[gi] do
        bi = bi + 1
        local b = Group.all[gi].buttons[bi]
        if b then return gi * SPAN + bi, b end
        gi, bi = gi + 1, 0
    end
end

function Group.Buttons()
    return nextButton, nil, SPAN
end

-- Tiles per line: a group's five by default (the header then keeps each group
-- together). Any other number lists members in order. "Group, then role"
-- always puts one group per line.
function Group.PerLine(cfg)
    if cfg.sortBy == "grouprole" then return Group.PER_GROUP end
    local n = cfg.perLine
    if type(n) ~= "number" or n < 1 then return Group.PER_GROUP end
    return math.floor(n)
end

-- Raid groups shown: 1 to n (raid.groups), anything else means all of them.
function Group.GroupsShown(cfg, groups)
    local n = tonumber(cfg.groups)
    if n and n >= 1 and n < groups then return math.floor(n) end
    return groups
end

-- Which way the tiles run: "columns" (each line a column, left to right) or
-- "rows" (each line a row, stacked down).
function Group.Direction(cfg)
    return cfg.direction == "rows" and "rows" or "columns"
end

-- The holder corner the tiles start from: top left, unless they grow up from
-- the bottom (growUp) or leftward from the right (growLeft), so a small group
-- sits near that edge.
function Group.Corner(cfg)
    return (cfg.growUp == true and "BOTTOM" or "TOP") .. (cfg.growLeft == true and "RIGHT" or "LEFT")
end

-- The y offset from the holder's corner, past Ribbon's reach (Group:Pads).
local function cornerY(cfg, holder)
    if cfg.growUp == true then return holder.padDown or 0 end
    return -(holder.padUp or 0)
end

-- Where a header is held in the holder: its corner, or with growCenter the
-- middle of the side the lines start from. The game's header sizes itself to
-- the members it shows (configureChildren), so held by the middle a group
-- that isn't full stays centered, in a fight too. Returns the point and its
-- y offset.
function Group.Anchor(cfg, holder)
    if cfg.growCenter ~= true then return Group.Corner(cfg), cornerY(cfg, holder) end
    if Group.Direction(cfg) == "rows" then
        return cfg.growUp == true and "BOTTOM" or "TOP", cornerY(cfg, holder)
    end
    return cfg.growLeft == true and "RIGHT" or "LEFT", ((holder.padDown or 0) - (holder.padUp or 0)) / 2
end

-- How much room count members take, laid out per cfg in rows or columns. w, h
-- are the button's size (defaults to the settings'). Returns width, height.
-- nest: Group.NestCut, how much closer tiles side by side sit.
function Group.Footprint(cfg, count, rows, w, h, nest)
    w, h, nest = w or cfg.width, h or cfg.height, nest or 0
    local per = Group.PerLine(cfg)
    local lines = math.max(1, math.ceil(count / per))
    per = math.min(per, count)
    local long = per * (rows and w or h) + (per - 1) * (cfg.spacing - (rows and nest or 0))
    local across = lines * (rows and h or w) + (lines - 1) * (cfg.groupSpacing - (rows and 0 or nest))
    if rows then return long, across end
    return across, long
end

-- Tiles shaped like a slanted box (both ends angled the same way, / and / or
-- \ and \) leave a strip as wide as the angled end between two of them side
-- by side, even with no spacing: one tile's edge leans in at the bottom, the
-- next one's at the top. Returns that width, so tiles side by side can step
-- that much closer and the spacing is measured between the angled edges.
-- 0 for any other shape, whose ends already meet at a corner.
function Group.NestCut(cfg, spec, region)
    if type(cfg) ~= "table" or type(spec) ~= "table" or not spec.slant then return 0 end
    local side, under = UF.FrameEnds({ spec = spec }, cfg)
    if side ~= "both" or (under ~= "left" and under ~= "right") then return 0 end
    return Pixel.Snap(region or UIParent, (tonumber(cfg.height) or 0) * UF.FrameSlope(cfg))
end

function Group:Nest(cfg) return Group.NestCut(cfg, self.opts.spec, self.holder) end

-- The style's reach (UF.StyleReach): the first frame's name row reaches above
-- the holder and the last one's power line below it, so the holder (the unlock
-- handle) includes them and the frames start this far down inside it. Returns
-- up, down, or 0, 0 for a group that can't take a style.
function Group:Pads(cfg)
    if not self.opts.spec.styled then return 0, 0 end
    return UF.StyleReach(cfg, self.holder or UIParent)
end

-- The settings in use: a sweep step's (Sweep.lua), or the group's own.
function Group:Config()
    if self.sweep then
        local _, _, d = self.opts.config()
        return self.sweep.cfg, self.sweep.text, d or { range = {} }
    end
    return self.opts.config()
end

function Group:IsOn(cfg)
    if self.opts.isOn then return self.opts.isOn(cfg) end
    return cfg.enabled == true
end

-- "Group, then role" is on for a group that has per-group headers.
function Group:Split(cfg)
    return #self.headers > 0 and cfg.sortBy == "grouprole"
end

-- A button the header just made: bare, sized by the snippet, cheap. It's set up
-- the moment it first gets a member, in combat too. Setting up a button takes
-- about 60 ms, so nobody pays for the raid's forty until they're in a raid.
function Group:Take(b)
    if b.taken then return end
    b.taken = true
    self.bare[#self.bare + 1] = b
    local g = self
    b:HookScript("OnAttributeChanged", function(btn, name, value)
        if name ~= "unit" or g.making then return end
        if not btn.spec then
            if value ~= nil then g:Dress(btn) end
            return
        end
        -- The header sets this on every roster update, usually to the same unit.
        -- Only an actual change rewires the events and auras.
        if value == btn.unitToken then return end
        -- A spare taken: dress the next one ahead.
        if btn.unitToken == nil and value ~= nil then g:DressAhead() end
        btn.unitToken = value
        if g.opts.unitChanged then g.opts.unitChanged(btn, value) end
        -- Record who it is now, so the roster pass a frame later (Units.lua)
        -- doesn't redo all of this.
        btn.rosterWho = type(value) == "string" and UnitExists(value) and ns.WhoOn(value) or nil
        UF.RegisterUnitEvents(btn)
        GP.PointAuras(btn)
        ns.GroupPrivate.Update(btn)
        UF.UpdateAll(btn, true)
        GP.UpdateTargetMark(btn)
        -- Notify once it's redrawn, so a listener reads the new member's tile.
        DUI.APIReport.Unit(g.key, btn, type(value) == "string" and value or nil, false)
    end)
    -- Right-clicks open the unit menu like the other frames. Protected.
    if InCombatLockdown() then
        DUI.AfterCombat(function() b:RegisterForClicks("AnyUp") end, "clicks:" .. (b:GetName() or tostring(b)))
    else
        b:RegisterForClicks("AnyUp")
    end
    if b:GetAttribute("unit") ~= nil then self:Dress(b) end
end

-- Sets up a button for its first member, possibly in combat. Nothing here is
-- protected and its size came from the snippet. In combat its aura rows and
-- containers (protected parent) are laid out once the fight is over.
function Group:Dress(b)
    if b.spec then return end
    for i, bare in ipairs(self.bare) do
        if bare == b then table.remove(self.bare, i); break end
    end
    UF.Build(b, self.opts.spec)
    b.group = self
    if not self.opts.plain then
        GP.CreateDispel(b)
        GP.CreateTint(b)
        GP.CreateGlow(b)
    end
    GP.MakeTargetMark(b)
    -- The light a fight starting runs along its top edge (Moments.lua).
    ns.Moments.Prepare(b)
    if self.opts.auraGroups then
        b.auraSet = ns.AuraGroups.Create(b, type(b.unitToken) == "string" and b.unitToken or nil)
    end
    if self.opts.dress then self.opts.dress(b) end
    if not self.opts.plain then ns.GroupPrivate.Create(b) end
    self.buttons[#self.buttons + 1] = b
    if type(ClickCastFrames) == "table" then ClickCastFrames[b] = true end
    -- Click-casting bindings (ClickCast.lua).
    ns.ClickCast.Dress(b)
    -- Unit first, so Wire registers its unit events once and the roster pass a
    -- frame later knows who it already drew.
    b.unitToken = b:GetAttribute("unit")
    if self.opts.unitChanged then self.opts.unitChanged(b, b.unitToken) end
    b.rosterWho = type(b.unitToken) == "string" and UnitExists(b.unitToken) and ns.WhoOn(b.unitToken) or nil
    UF.Wire(b)
    GP.PointAuras(b)
    local cfg, text, d = self:Config()
    if cfg then
        local fighting = InCombatLockdown()
    -- The snippet sized it. Out of combat here, so the layout below reads the
    -- header's size regardless of what ran first.
        local hdr = b:GetParent() or self.header
        local w, ht = hdr:GetAttribute("unitWidth"), hdr:GetAttribute("unitHeight")
        if not fighting and type(w) == "number" and type(ht) == "number" then b:SetSize(w, ht) end
        self:LayoutButton(b, cfg, text, d.range, fighting)
        if fighting then
            -- Placed now so a member who joins mid-fight shows auras. The
            -- containers aren't protected and their counts are allowed in
            -- combat. The client's locked buttons take their size once
            -- restrictions lift (Auras.lua). Done again after the fight.
            DUI.SafeCall(self.LayoutAuras, self, b, cfg, text)
            local g = self
            DUI.AfterCombat(function()
                local c, t = g:Config()
                if c then g:LayoutAuras(b, c, t) end
            end, "dress:" .. (b:GetName() or tostring(b)))
        end
    end
    UF.UpdateAll(b, true)
    DUI.APIReport.Made(self.key, b, type(b.unitToken) == "string" and b.unitToken or nil, false)
    -- Known to the API now, so a plugin's claim on its shell holds from the start.
    ns.UF.SyncClaims(b)
end

-- One button's settings: fades, the frame and its parts. Its size is the
-- header's. noAuras leaves the aura containers to the caller (in combat the
-- header may create a button mid-fight, see Group:Dress).
function Group:LayoutButton(b, cfg, text, range, noAuras)
    b.rangeFade, b.rangeAlpha = range.enabled, UF.RangeAlpha(range, true)
    -- Nested tiles overlap by the cut, so each gives up half of it at both
    -- ends: a click lands on the tile whose angled edge it's on (UF.SetHitRect).
    b.nestInset = self:Nest(cfg) / 2
    self:WearIcons(b)
    UF.Layout(b, cfg, text, true)
    -- A frame with a portrait sets its hit rect with the ring (UF.LayoutPortrait).
    if not b.spec.portrait then UF.SetHitRect(b, 0, 0) end
    GP.LayoutTargetMark(b, cfg)
    GP.UpdateTargetMark(b)
    if not noAuras then self:LayoutAuras(b, cfg, text) end
    if self.opts.layoutButton then self.opts.layoutButton(b) end
end

-- The class icon style and each class's pick (Extras), as the single frames
-- use them (Units.lua).
function Group:WearIcons(b)
    local _, _, d = self.opts.config()
    local p = d and d.portraits
    UF.WearIcons(b, p)
end

-- The button's aura containers: dispel and the aura groups. Containers on a
-- protected parent are allowed in combat (Group:Dress) and redone afterwards.
-- The boss debuff slots too (their anchors wait out combat on their own).
function Group:LayoutAuras(b, cfg)
    if self.opts.plain then return end
    GP.LayoutDispel(b, cfg)
    if b.auraSet then GP.LayoutDefensive(b, cfg) end
    ns.GroupPrivate.Layout(b, cfg)
    if b.auraSet then
        local box = ns.AuraGroups.Box(b, cfg)
        DUI.SafeCall(ns.AuraGroups.Place, b.auraSet, b, cfg.auras, box, cfg.iconBorder)
        DUI.SafeCall(ns.Indicators.Place, b.auraSet, b, cfg.indicators, box)
    end
end

-- How far everything a member's or tile's settings can put around it reaches
-- past it: up, down, left, right, in its own units. Counted from the settings
-- (every icon a group may show, a pet, target or cast bar that is switched
-- on), never from what shows now, so a layout made from it holds through a
-- fight. Reads only.
Group.REACH_NAME = 12   -- letters a name beside the frame is counted as, with no length limit set
function Group.Reach(b, cfg, text)
    local box = ns.AuraGroups.Box(b, cfg)
    local gap = ns.Spots.GAP
    local up, down = math.max(b.hitTop or 0, box.above), box.below
    local left, right = box.outL, box.outR
    local function side(spot, w, h, x, y)
        if spot == "above" or spot:find("^outtop") then up = math.max(up, h + gap + box.above + y) end
        if spot == "below" or spot:find("^outbottom") then down = math.max(down, h + gap + box.below - y) end
        if spot:find("^out.*left$") then left = math.max(left, w + gap + box.outL - x) end
        if spot:find("^out.*right$") then right = math.max(right, w + gap + box.outR + x) end
    end
    -- Each aura group with every row its count can fill.
    for _, c in ns.AuraGroups.Containers(b.auraSet) do
        local rec = ns.AuraGroups.Placed(c)
        if rec and rec.on and rec.max > 0 then
            local rows = math.ceil(rec.max / math.max(1, rec.per))
            local h = rows * rec.s[2] + (rows - 1) * rec.gap
            if rec.timers and (rec.spot == "below" or rec.spot:find("^outbottom")) then h = h + rec.timeSize * 0.6 end
            side(rec.spot, ns.Spots.Out(rec.spot, rec.cornerGrow, rec.L.line, rec.s[1]), h, rec.x, rec.y)
        end
    end
    -- Role, marker, crown and dispel icons at an outside spot.
    for _, k in ipairs(ns.AuraGroups.CORNER_ICONS) do
        local s, size = cfg[k[2]], (tonumber(cfg[k[3]]) or 0) + gap
        if cfg[k[1]] ~= false and type(s) == "string" then side(s, size - gap, size - gap, 0, 0) end
    end
    local function more(u, d, l, r)
        up, down, left, right = math.max(up, u), math.max(down, d), math.max(left, l), math.max(right, r)
    end
    if b.spec and b.spec.pets then
        more(ns.PartyPets.Reach(b, true))
        more(ns.PartyTargets.Reach(b, true))
        more(ns.PartyCasts.Reach(b))
    end
    -- A name beside the frame: as wide as its length limit, or a usual name.
    local pos = cfg.namePos
    if type(pos) == "string" and pos:find("^out") and cfg.showName ~= false then
        local n = tonumber(cfg.nameLimitLen) or 0
        if n <= 0 then n = Group.REACH_NAME end
        local w = n * (type(text) == "table" and tonumber(text.name) or 12) * 0.55 + 4
        if pos:find("left$") then left = math.max(left, w) else right = math.max(right, w) end
    end
    return up, down, left, right
end

-- Sets up one secure header: its buttons' template, the fixed attributes, the
-- size snippet, Clique, and setup for each button it creates.
function Group:MakeHeader(name, parent)
    local h = CreateFrame("Frame", name, parent, self.opts.template or "SecureGroupHeaderTemplate")
    h:SetAttribute("template", UF.BUTTON_TEMPLATE)   -- also pingable (UnitFrames.lua)
    for k, v in pairs(self.opts.attrs) do h:SetAttribute(k, v) end
    h:SetAttribute("initialConfigFunction", INIT)
    -- Clique's own header integration: point the header at Clique's click-cast
    -- header so every member button it creates registers for click-casting.
    -- A group header has no SetFrameRef method, so the game's helper sets it.
    if ClickCastHeader and SecureHandlerSetFrameRef then
        SecureHandlerSetFrameRef(h, "clickcast_header", ClickCastHeader)
    end
    local g = self
    h.initialConfigFunction = function(_, n)
        local b = _G[n]
        if b then g:Take(b) end
    end
    h:HookScript("OnShow", function() g:DressAhead() end)
    return h
end

-- Whether any of this group's headers is on screen: you're in the group it shows.
function Group:InUse()
    if self.header and self.header:IsShown() then return true end
    for _, h in ipairs(self.headers) do
        if h:IsShown() then return true end
    end
    return false
end

-- Dressing a button is the slowest thing a group does (60 ms and more in game),
-- so waiting for its first member stalled a frame on every join that reached a
-- new slot. Once the group is on screen, SPARE empty tiles are kept dressed so
-- a join only hands a ready tile its member. Only a few: dressing the whole
-- raid after a reload was seconds of stutter for tiles that may never fill.
-- One at a time, DRESS_GAP seconds apart, never in a fight. Alone they stay
-- bare (Take).
Group.SPARE = 2
Group.DRESS_GAP = 1

-- Dressed tiles with nobody on them yet.
function Group:Spares()
    local n = 0
    for _, b in ipairs(self.buttons) do
        if b:GetAttribute("unit") == nil then n = n + 1 end
    end
    return n
end

function Group:DressAhead()
    if self.dressing or not self.bare[1] then return end
    self.dressing = true
    local g = self
    C_Timer.After(Group.DRESS_GAP, function()
        g.dressing = false
        if InCombatLockdown() then
            DUI.AfterCombat(function() g:DressAhead() end, "dressAhead:" .. tostring(g.key))
            return
        end
        if g.sweep or not g:InUse() or g:Spares() >= Group.SPARE then return end
        local b = g.bare[1]
        if not b then return end
        g:Dress(b)
        g:DressAhead()
    end)
end

function Group:Create()
    local o = self.opts
    local holder = CreateFrame("Frame", o.name .. "Holder", UIParent)
    local h = self:MakeHeader(o.name .. "Header", holder)
    Group.SetSort(h, "GROUP", Group.GROUP_ORDER)
    h:SetAttribute("maxColumns", math.ceil(o.maxCount / Group.PER_GROUP))
    h:SetAttribute("unitsPerColumn", Group.PER_GROUP)
    -- Members top to bottom, lines as columns, left to right.
    h:SetAttribute("point", "TOP")
    h:SetAttribute("columnAnchorPoint", "LEFT")
    h:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    -- "Group, then role": one header per raid group, each its own line, members
    -- by role. Off until that sort is picked (SetEnabled).
    for i = 1, o.groupHeaders or 0 do
        local gh = self:MakeHeader(o.name .. "Group" .. i .. "Header", holder)
        gh:SetAttribute("groupFilter", tostring(i))
        Group.SetSort(gh, "ASSIGNEDROLE", Group.ROLE_ORDER, "INDEX")
        gh:SetAttribute("unitsPerColumn", Group.PER_GROUP)
        gh:SetAttribute("maxColumns", 1)
        self.headers[i] = gh
    end
    self.holder, self.header = holder, h
    return holder
end

-- A header's grouping and sort. A shown header updates on every attribute set
-- and splits its order whenever it groups, so the order goes on before the
-- grouping and comes off after it. Protected, out of combat only.
Group.GROUP_ORDER = "1,2,3,4,5,6,7,8"
function Group.SetSort(h, groupBy, order, method)
    if groupBy then
        h:SetAttribute("groupingOrder", order)
        h:SetAttribute("groupBy", groupBy)
    else
        h:SetAttribute("groupBy", nil)
        h:SetAttribute("groupingOrder", nil)
    end
    if method then h:SetAttribute("sortMethod", method) end
end

-- The headers' growth for a direction. Protected, out of combat only.
function Group:ApplyDirection(cfg)
    local h = self.header
    local rows = Group.Direction(cfg) == "rows"
    local up, left, s = cfg.growUp == true, cfg.growLeft == true, cfg.spacing
    -- Side by side (frames in a row, or columns of them), slanted boxes nest.
    local nest = self:Nest(cfg)
    local across = cfg.groupSpacing - (rows and 0 or nest)
    -- The game's header steps each member by the offset's own sign past the
    -- point's other side (see its group header code), so up and left are
    -- positive y and negative x.
    local point, xo, yo, anchor = up and "BOTTOM" or "TOP", 0, up and s or -s, left and "RIGHT" or "LEFT"
    if rows then
        s = s - nest
        point, xo, yo, anchor = left and "RIGHT" or "LEFT", left and -s or s, 0, up and "BOTTOM" or "TOP"
    end
    for _, hh in ipairs({ h, unpack(self.headers) }) do
        hh:SetAttribute("point", point)
        hh:SetAttribute("xOffset", xo)
        hh:SetAttribute("yOffset", yo)
        hh:SetAttribute("columnAnchorPoint", anchor)
        hh:SetAttribute("columnSpacing", across)
    end
    -- Tiles per line: by group (five), or members listed in order.
    local per = Group.PerLine(cfg)
    local sort = Group.SORT_ATTRS[cfg.sortBy]
    if sort then
        Group.SetSort(h, sort.groupBy, sort.groupingOrder, sort.sortMethod)
    elseif per == Group.PER_GROUP then
        Group.SetSort(h, "GROUP", Group.GROUP_ORDER, "INDEX")
    else
        Group.SetSort(h, nil, nil, "INDEX")
    end
    -- Raid groups shown: 1 to n (showing all leaves the filter off).
    local groups = math.ceil(self.opts.maxCount / Group.PER_GROUP)
    local n = Group.GroupsShown(cfg, groups)
    if n < groups then
        local list = {}
        for i = 1, n do list[i] = i end
        h:SetAttribute("groupFilter", table.concat(list, ","))
    else
        h:SetAttribute("groupFilter", nil)
    end
    h:SetAttribute("unitsPerColumn", per)
    h:SetAttribute("maxColumns", math.ceil(self.opts.maxCount / per))
    self.rows = rows
    return rows
end

-- "Group, then role": each group header at its group's slot in the holder, with
-- the main header's tile size and "Hide yourself" setting. Slots are fixed, so
-- group 3 is always the third line even if 1 or 2 is empty.
-- Protected, out of combat only.
function Group:PlaceGroupHeaders(cfg, w, ht, rows)
    local corner, y0 = Group.Anchor(cfg, self.holder)
    local sx, sy = cfg.growLeft == true and -1 or 1, cfg.growUp == true and 1 or -1
    for i, gh in ipairs(self.headers) do
        gh:SetAttribute("unitWidth", w)
        gh:SetAttribute("unitHeight", ht)
        gh:SetAttribute("showPlayer", cfg.hideSelf ~= true)
        gh:ClearAllPoints()
        if rows then
            gh:SetPoint(corner, self.holder, corner, 0, y0 + sy * (i - 1) * (ht + cfg.groupSpacing))
        else
            gh:SetPoint(corner, self.holder, corner, sx * (i - 1) * (w + cfg.groupSpacing - self:Nest(cfg)), y0)
        end
    end
end

-- Sizes the holder to the group shown (while previewing, the preview's). Kept to
-- what's there so it never reaches past the screen edge, since it's clamped
-- to it. Protected, out of combat only.
function Group:Resize(cfg)
    local holder = self.holder
    local rows, count
    if self:Previewing() and self:EnsurePreview() then
        rows = self:PreviewRows(cfg)
        count = self.opts.previewCount(cfg)
    else
        rows = Group.Direction(cfg) == "rows"
        count = self.opts.count(cfg)
    end
    local fw, fh = Group.Footprint(cfg, count, rows, holder.tileW, holder.tileH, self:Nest(cfg))
    holder:SetSize(fw, fh + (holder.padUp or 0) + (holder.padDown or 0))
end

-- The game's header only ever adds points to a button it shows (its
-- configureChildren never clears them), so a tile keeps an anchor from the
-- last layout unless the new one has the same name. After a change of
-- direction, tiles per line or raid size, tiles were pulled two ways, leaving
-- holes and long columns until a reload. So once the attributes are set, every
-- tile is cleared and each header places its tiles again from scratch (a
-- hidden one does that as it shows). Protected, out of combat only.
function Group:Replace()
    for _, hh in ipairs({ self.header, unpack(self.headers) }) do
        local i = 1
        local b = hh:GetAttribute("child1")
        while b do
            b:ClearAllPoints()
            i = i + 1
            b = hh:GetAttribute("child" .. i)
        end
        -- Any attribute set runs the header's update while it's shown.
        hh:SetAttribute("point", hh:GetAttribute("point"))
    end
end

-- Protected (header attributes, sizes), so only call through DUI.AfterCombat.
function Group:Layout(cfg, text, range)
    if self.sweep then cfg, text = self.sweep.cfg, self.sweep.text end
    local h, holder = self.header, self.holder
    local g = DUI.DB.General()
    holder:SetScale(DUI.Movers.Scale(self.opts.scaleKey or ("unitframes." .. tostring(self.key))))
    local w = 2 * Pixel.Snap(holder, cfg.width / 2)
    local ht = 2 * Pixel.Snap(holder, cfg.height / 2)
    h:SetAttribute("unitWidth", w)
    h:SetAttribute("unitHeight", ht)
    holder.padUp, holder.padDown = self:Pads(cfg)
    h:ClearAllPoints()
    local at, y = Group.Anchor(cfg, holder)
    h:SetPoint(at, holder, at, 0, y)
    local rows = self:ApplyDirection(cfg)
    self:PlaceGroupHeaders(cfg, w, ht, rows)
    holder.tileW, holder.tileH = w, ht
    self:Resize(cfg)
    for _, b in ipairs(self.bare) do b:SetSize(w, ht) end
    for _, b in ipairs(self.buttons) do
        b:SetSize(w, ht)
        self:LayoutButton(b, cfg, text, range)
        UF.UpdateAll(b, true)
        DUI.APIReport.Styled(self.key, b, false)
    end
    local on = self:IsOn(cfg)
    self:LayoutPreview(cfg, text, w, ht)
    -- Redraw the samples so a setting changed in test mode shows.
    if DUI.testMode then self:ShowPreview(on) end
    -- You can be left out of your own group.
    h:SetAttribute("showPlayer", cfg.hideSelf ~= true)
    if self.opts.solo then h:SetAttribute("showSolo", self.opts.solo(cfg) == true) end
    self:Replace()
    self:ApplyTestAlpha()
    self:SetEnabled(on, cfg)
    self:MakeAhead()
    DUI.Fire("FrameLaidOut", "unitframes." .. tostring(self.key))
end

-- Creates every button bare before it's needed. The client never runs a
-- header's initialConfigFunction for a button made during combat (no error,
-- just an empty frame with no size), so someone joining then would show
-- nothing. A header creates buttons for a negative startingIndex regardless of
-- who's in the group (SecureGroupHeaders.lua, configureChildren; EllesmereUI,
-- Grid2 and Cell do the same), and the second SetAttribute restores everyone.
-- Setting them all up here would stall every load for seconds, so Group:Take
-- leaves that until the first member arrives.
function Group:MakeOn(h, want)
    if not h:GetAttribute("child" .. want) then
        local shown, first = h:IsShown(), h:GetAttribute("startingIndex")
        self.making = true   -- the members' units shift for a moment, which isn't a real change
        h:Show()
        h:SetAttribute("startingIndex", 1 - want)
        h:SetAttribute("startingIndex", first)
        if not shown then h:Hide() end
        self.making = false
    end
    -- One that got its member during the shift.
    for i = #self.bare, 1, -1 do
        local b = self.bare[i]
        if b:GetAttribute("unit") ~= nil then self:Dress(b) end
    end
end

-- Called from Group:Layout, so out of combat (the module itself is built after
-- combat). No header ever needs a button it doesn't have during a fight.
function Group:MakeAhead()
    if self.sweep then return end
    local cfg = self:Config()
    if not cfg or not self:IsOn(cfg) then return end
    if self:Split(cfg) then
        for i = 1, Group.GroupsShown(cfg, #self.headers) do self:MakeOn(self.headers[i], Group.PER_GROUP) end
    else
        self:MakeOn(self.header, self.opts.maxCount)
    end
    self:DressAhead()
end

local function drive(h, cond)
    if cond then
        RegisterStateDriver(h, "visibility", cond)
    else
        UnregisterStateDriver(h, "visibility")
        h:Hide()
    end
end

-- On: the single header, or with "Group, then role" a header per shown group.
function Group:SetEnabled(on, cfg)
    local cond = on and self.opts.visibility(cfg) or nil
    local split = cond ~= nil and self:Split(cfg)
    drive(self.header, not split and cond or nil)
    local n = Group.GroupsShown(cfg, #self.headers)
    for i, gh in ipairs(self.headers) do
        drive(gh, split and i <= n and cond or nil)
    end
end

-- While previewing, the real buttons can step aside. Alpha works in combat too.
function Group:ApplyTestAlpha()
    if not self.header then return end
    local a = (self:Previewing() and self.opts.hideHeaderInTest) and 0 or 1
    self.header:SetAlpha(a)
    for _, gh in ipairs(self.headers) do gh:SetAlpha(a) end
end

-- A sweep shows its group even with the test box unticked.
function Group:Previewing()
    if self.opts.previewOf then return self.opts.previewOf:Previewing() end
    return self.revealed == true or (DUI.testMode and (self.sweep ~= nil or DUI.TestPartShown(self.key)))
end

-- Samples: plain buttons filled with sample members. Test mode uses the
-- group's own on its holder. Other windows (an options page's live sample)
-- make their own on their own frame.

function Group:PreviewRows(cfg)
    return cfg.direction == "rows"
end

-- A plain sample button on parent, built like the group's own, with its sample
-- dispel icon and highlight. dress (optional) adds the group's extra parts.
function Group:NewSampleButton(parent, i, dress)
    local b = CreateFrame("Button", nil, parent)
    UF.Build(b, self.opts.spec)
    b.unitToken = self.opts.sampleUnit(i)
    b.preview = true
    b.group = self
    b.sampleDispel = CreateFrame("Frame", nil, b)
    b.sampleDispel:SetFrameLevel(b:GetFrameLevel() + 8)
    b.sampleDispel.edge = b.sampleDispel:CreateTexture(nil, "BACKGROUND")
    b.sampleDispel.edge:SetAllPoints(b.sampleDispel)
    b.sampleDispel.edge:SetColorTexture(1, 1, 1, 1)
    b.sampleDispel.icon = b.sampleDispel:CreateTexture(nil, "ARTWORK")
    b.sampleDispel.icon:SetPoint("TOPLEFT", b.sampleDispel, "TOPLEFT", 1, -1)
    b.sampleDispel.icon:SetPoint("BOTTOMRIGHT", b.sampleDispel, "BOTTOMRIGHT", -1, 1)
    b.sampleDispel.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    b.sampleDispel:Hide()
    -- The tint just over the health bar, like the real one (GP.CreateTint).
    b.sampleHLFrame = CreateFrame("Frame", nil, b)
    b.sampleHLFrame:SetAllPoints(b)
    b.sampleHLFrame:SetFrameLevel((b.health or b):GetFrameLevel() + 1)
    b.sampleHL = GP.MakeHighlight(b.sampleHLFrame)
    b.sampleHLFrame:Hide()
    -- The glow and the border sit under the portrait, like the real ones (GP.CreateGlow).
    b.sampleGlowFrame = CreateFrame("Frame", nil, b)
    b.sampleGlowFrame:SetAllPoints(b)
    b.sampleGlowFrame:SetFrameLevel(b:GetFrameLevel() + 1)
    b.sampleHL.glow = GP.MakeGlow(b.sampleGlowFrame)
    for _, t in ipairs(b.sampleHL.strips) do t:SetParent(b.sampleGlowFrame) end
    b.sampleGlowFrame:Hide()
    -- A big defensive's light, its own frame like the real one (GP.LayoutDefensive).
    b.sampleDef = CreateFrame("Frame", nil, b)
    b.sampleDef:SetAllPoints(b)
    b.sampleDef:SetFrameLevel(b:GetFrameLevel() + 1)
    b.sampleDef.glow, b.sampleDef.highlight = GP.MakeGlow(b.sampleDef), GP.MakeHighlight(b.sampleDef)
    b.sampleDef:Hide()
    GP.MakeTargetMark(b)
    if dress then dress(b) end
    return b
end

-- The samples are only built the first time test mode shows them. Forty raid
-- tiles and five party tiles that most players never look at made every login
-- slower and heavier.
function Group:CreatePreview()
    self.previewWanted = true
end

function Group:EnsurePreview()
    if self.preview or not self.previewWanted then return self.preview end
    self.preview = {}
    for i = 1, self.opts.previewMax or self.opts.maxCount do
        local b = self:NewSampleButton(self.holder, i, self.opts.dress)
        b:Hide()
        self.preview[i] = b
    end
    if self.opts.previewMade then self.opts.previewMade(self.preview) end
    local cfg, text = self:Config()
    local holder = self.holder
    if cfg and holder.tileW then self:LayoutPreview(cfg, text, holder.tileW, holder.tileH) end
    return self.preview
end

-- Lays sample buttons out from the holder's corner (Group.Corner) the same way
-- real ones are placed: w by h each, in lines of Group.PerLine, across or down.
-- top, down: Ribbon's reach above and below them (Group:Pads).
function Group:LayoutSamples(list, holder, cfg, text, w, h, top, down)
    top, down = top or 0, down or 0
    local per = Group.PerLine(cfg)
    local rows = self:PreviewRows(cfg)
    local corner = Group.Corner(cfg)
    local sx, sy = cfg.growLeft == true and -1 or 1, cfg.growUp == true and 1 or -1
    local y0 = cfg.growUp == true and down or -top
    local nest = Group.NestCut(cfg, self.opts.spec, holder)
    for i, b in ipairs(list) do
        local line = math.floor((i - 1) / per)
        local member = (i - 1) % per
        local x, y
        if rows then
            x, y = member * (w + cfg.spacing - nest), line * (h + cfg.groupSpacing)
        else
            x, y = line * (w + cfg.groupSpacing - nest), member * (h + cfg.spacing)
        end
        b:ClearAllPoints()
        b:SetSize(w, h)
        b:SetPoint(corner, holder, corner, sx * x, y0 + sy * y)
        self:WearIcons(b)
        UF.Layout(b, cfg, text, true)
        local T = Pixel.Px(b, Style.BorderPx(b))
        local spot = cfg.dispelPos or "topright"
        UF.PlaceSpot(b.sampleDispel, b, b, spot, T + UF.CornerPad(b, spot) - 1, T, cfg.dispelX, cfg.dispelY)
        b.sampleDispel:SetSize(cfg.dispelSize, cfg.dispelSize)
        b.showDispel = cfg.showDispel
        b.showHighlight = cfg.dispelGlow == true or (cfg.dispelHighlight or "none") ~= "none"
        GP.StyleHighlight(b.sampleHL, b, cfg)
        GP.LayoutTargetMark(b, cfg)
        b.tintAlpha = cfg.dispelAlpha or 0.3
    end
end

function Group:LayoutPreview(cfg, text, w, h)
    if not self.preview then return end
    self:LayoutSamples(self.preview, self.holder, cfg, text, w, h, self.holder.padUp, self.holder.padDown)
end

-- Fills the first count sample buttons with sample members and hides the rest.
-- noAuras leaves off every aura piece (the test box's Auras tick).
function Group:FillSamples(list, count, cfg, noAuras)
    for i, b in ipairs(list) do
        if i <= count then
            b.noAuras = noAuras == true
            -- The options page's single tile (b.fullSample) carries every piece.
            b.test = b.fullSample and self.opts.fullSample and self.opts.fullSample(cfg) or self.opts.sampleFor(i, cfg)
            b:Show()
            -- Registered with the API as a preview while shown (never a lookup).
            if b.apiSeen then DUI.APIReport.Unit(self.key, b, b.unitToken, true)
            else b.apiSeen = true; DUI.APIReport.Made(self.key, b, b.unitToken, true) end
            UF.ShowSample(b)
            local kind = not b.noAuras and b.test.dispel or nil
            local d = b.sampleDispel
            if kind and b.showDispel then
                local c = ns.Auras.DISPEL_COLORS[kind]
                d.edge:SetVertexColor(Style.Soften(c[1], c[2], c[3]))
                d.icon:SetTexture(Group.SAMPLE_DISPEL_ICON)
            end
            d:SetShown(kind ~= nil and b.showDispel == true)
            local hl = b.sampleHL
            if kind and b.showHighlight then
                local c = ns.Auras.DISPEL_COLORS[kind]
                local r, g, bl = Style.Soften(c[1], c[2], c[3])
                -- Strength goes into the color itself. A texture's own alpha
                -- didn't take effect in game.
                hl.tint:SetAlpha(1)
                hl.tint:SetColorTexture(r, g, bl, b.tintAlpha or 0.3)
                for _, t in ipairs(hl.strips) do t:SetVertexColor(r, g, bl, 1) end
                for _, t in pairs(hl.glow) do t:SetVertexColor(r, g, bl, 1) end
            end
            b.sampleHLFrame:SetShown(kind ~= nil and b.showHighlight == true)
            b.sampleGlowFrame:SetShown(kind ~= nil and b.showHighlight == true)
            local mark = b.test.target == true and b.markOn == true
            b.targetMark:SetShown(mark)
            b.targetMark:SetAlpha(mark and 1 or 0)
            if self.opts.showSample then self.opts.showSample(b, i, cfg) end
            GP.ShowDefensiveSample(b, cfg)
            if b.noAuras then ns.GroupPrivate.HideSample(b) else ns.GroupPrivate.ShowSample(b, i, cfg) end
        else
            b.test = nil
            b:Hide()
            if b.apiSeen then DUI.APIReport.Gone(self.key, b, true) end   -- stays known, showing it again is only a unit change
            b.targetMark:Hide()
            if self.opts.hideSample then self.opts.hideSample(b) end
            ns.GroupPrivate.HideSample(b)
        end
    end
end

function Group:ShowPreview(on)
    local hiddenByThisTestMode = DUI.testMode and self.opts.hideInTest and self.opts.hideInTest()
    on = on and self:Previewing() and not hiddenByThisTestMode
    if on then self:EnsurePreview() end
    if not self.preview then return end
    local cfg = self:Config()
    local count = cfg and self.opts.previewCount(cfg) or #self.preview
    self:FillSamples(self.preview, on and count or 0, cfg, not ns.Test.ShowsAuras())
end
