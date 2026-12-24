-- Reads retail's talents for the talents page (TalentData.lua reads WoW:
-- Forever's). Retail keeps the class, spec and hero talents in one tree:
--   the points a talent costs say whether it is a class or a spec one,
--   subTreeID says which hero tree it belongs to,
--   and one more node, never drawn, holds the pick between the hero trees.
-- The same plain tables come out as on Forever, with more in them:
--   trees     class, hero (from the level that shows it) and spec, each with kind
--   heroes    every hero tree of the spec: { id, name, desc, atlas, active, entryID, points, spent, tree }
--   heroState "active", "choose" (none picked yet), "locked" (next level) or nil
--   points    what's left to spend: { class, spec, hero }
-- A node has bought (the points in it; rank also counts free ones), broken (what
-- it leaned on was taken back), picks (a choice talent's options) and rules.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local TD = ns.TalentData

local RT = {}
ns.RetailTrees = RT

RT.STEP = 600   -- between two talents in the game's own numbers; half steps are common

local call = TD.Call

-- Another player's spec comes from the inspect, and may be hidden in a PvP match.
local function specID(unit)
    local S = C_SpecializationInfo
    if unit then
        local id = type(S) == "table" and call(S.GetInspectSpecialization, unit)
        if DUI.IsSecret(id) or type(id) ~= "number" or id <= 0 then return nil end
        local _, name, _, icon = call(GetSpecializationInfoByID, id)
        return id, name, icon
    end
    local index = type(S) == "table" and call(S.GetSpecialization)
    if type(index) ~= "number" then return nil end
    local id, name, _, icon = call(S.GetSpecializationInfo, index)
    return id, name, icon
end

-- What still keeps a talent locked, the way the game's tooltip picks it
-- (TalentFrameBaseMixin:AddConditionsToTooltip): the furthest point gate, the
-- lowest level, and nothing of a kind that another met condition already covers.
local function rulesOf(C, configID, n)
    local gate, level, others, covered = nil, nil, {}, {}
    for _, id in ipairs(type(n.conditionIDs) == "table" and n.conditionIDs or {}) do
        local c = call(C.GetConditionInfo, configID, id)
        if type(c) == "table" then
            if c.isMet and c.isSufficient and c.type then covered[c.type] = true end
            if not c.isMet and type(c.tooltipFormat) == "string" and c.tooltipFormat ~= "" then
                if c.isGate then
                    if not gate or (c.spentAmountRequired or 0) > (gate.spentAmountRequired or 0) then gate = c end
                elseif type(c.playerLevel) == "number" then
                    if not level or c.playerLevel < level.playerLevel then level = c end
                else
                    others[#others + 1] = c
                end
            end
        end
    end
    local out = {}
    local function add(c, value)
        if not c or (c.type and covered[c.type]) then return end
        local ok, text = pcall(string.format, c.tooltipFormat, value or "", "")
        if ok and text ~= "" then out[#out + 1] = text end
    end
    add(gate, gate and gate.spentAmountRequired)
    add(level, level and level.playerLevel)
    for _, c in ipairs(others) do add(c, c.spentAmountRequired) end
    return #out > 0 and out or nil
end

local function look(C, configID, entryID)
    local entry = entryID and call(C.GetEntryInfo, configID, entryID)
    local def = type(entry) == "table" and entry.definitionID and call(C.GetDefinitionInfo, entry.definitionID) or nil
    local spellID = type(def) == "table" and def.spellID or nil
    local name, icon = TD.SpellLook(spellID, def)
    return name, icon, spellID, type(entry) == "table" and entry or nil
end

local function num(v, otherwise) return type(v) == "number" and v or otherwise end

local function kinds()
    local T = type(Enum) == "table" and Enum.TraitNodeType or {}
    return T.Tiered or 1, T.Selection or 2, T.SubTreeSelection or 3
end

-- The parts that change as points move, read again for each change.
function RT.State(node, n, pending)
    local bought = num(n.ranksPurchased, 0)
    node.bought = bought
    -- activeRank counts free ranks and ones from gear, and follows a staged
    -- point at once, so what is staged comes from the game's own list.
    node.max = math.max(num(node.tiered and n.totalMaxRanks or n.maxRanks, 1), 1)
    node.active = num(n.activeRank, bought)
    node.rank = math.min(math.max(node.active, bought), node.max)
    node.staged = pending[node.id] == true
    node.canBuy, node.canRefund = n.canPurchaseRank == true, n.canRefundRank == true and bought > 0
    node.edgesMet = n.meetsEdgeRequirements ~= false
    node.available = n.isAvailable ~= false and node.edgesMet and n.subTreeActive ~= false
    node.broken = bought > 0 and (not node.edgesMet or (not node.canBuy and n.isCascadeRepurchasable == true)) or false
    local entryID = type(n.activeEntry) == "table" and n.activeEntry.entryID or nil
    node.chosen = entryID ~= nil and node.rank > 0
    return entryID
end

local function readNode(C, configID, id, n, pending)
    local TIERED, SELECTION = kinds()
    local entries = type(n.entryIDs) == "table" and n.entryIDs or {}
    local node = { id = id, x = n.posX, y = n.posY, sub = n.subTreeID, tiered = n.type == TIERED and #entries > 1 or nil, edges = {} }
    local at = RT.State(node, n, pending)
    if n.type == SELECTION and #entries > 1 then
        node.picks = {}
        for i, entryID in ipairs(entries) do
            local name, icon, spellID = look(C, configID, entryID)
            node.picks[i] = { entryID = entryID, name = name, icon = icon, spellID = spellID, chosen = node.chosen and entryID == at }
        end
        node.choices = entries
    end
    node.entryID = at or entries[1]
    node.name, node.icon, node.spellID = look(C, configID, node.entryID)
    if node.tiered then
        -- The last talent's ranks are entries of their own, all under the first one's icon.
        node.tiers = {}
        for i, entryID in ipairs(entries) do
            local name, icon, spellID, entry = look(C, configID, entryID)
            node.tiers[i] = { entryID = entryID, name = name, icon = icon, spellID = spellID, max = entry and num(entry.maxRanks, 1) or 1 }
        end
        node.name, node.icon = node.tiers[1].name, node.tiers[1].icon
    end
    for _, e in ipairs(type(n.visibleEdges) == "table" and n.visibleEdges or {}) do
        if type(e) == "table" and type(e.targetNode) == "number" then
            node.edges[#node.edges + 1] = { to = e.targetNode, active = e.isActive == true }
        end
    end
    node.rules = rulesOf(C, configID, n)
    return node
end

-- Rows and columns from the tree's own top left corner; halves stay halves.
local function grid(t)
    local x, y
    for _, n in ipairs(t.nodes) do
        x, y = math.min(x or n.x, n.x), math.min(y or n.y, n.y)
    end
    t.cols, t.rows = 1, 1
    for _, n in ipairs(t.nodes) do
        n.col, n.row = (n.x - x) / RT.STEP, (n.y - y) / RT.STEP
        n.tree = t
        t.cols = math.max(t.cols, math.ceil(n.col) + 1)
        t.rows = math.max(t.rows, math.floor(n.row) + 1)
    end
    table.sort(t.nodes, function(a, b) if a.row ~= b.row then return a.row < b.row end return a.col < b.col end)
end

local function newTree(kind, name, icon) return { kind = kind, name = name or "", icon = icon, spent = 0, nodes = {}, cols = 1, rows = 1 } end

local function pendingOf(C, configID)
    local pending = {}
    local buys, _, swaps = call(C.GetStagedChanges, configID)
    for _, list in ipairs({ type(buys) == "table" and buys or {}, type(swaps) == "table" and swaps or {} }) do
        for _, id in ipairs(list) do pending[id] = true end
    end
    return pending
end

-- The hero trees of a spec and which one is in use, without their talents.
local function heroes(C, configID, spec, out)
    local CT = type(C_ClassTalents) == "table" and C_ClassTalents or {}
    local ids, level = call(CT.GetHeroTalentSpecsForClassSpec, configID, spec)
    out.heroes, out.heroLevel = {}, num(level, nil)
    local bySub, picker = {}, nil
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local info = call(C.GetSubTreeInfo, configID, id)
        if type(info) == "table" then
            local h = { id = id, name = info.name or "", desc = info.description, atlas = info.iconElementID, active = info.isActive == true,
                currency = info.traitCurrencyID, points = 0, spent = 0, tree = newTree("hero", info.name) }
            h.tree.atlas, h.tree.hero = h.atlas, h
            out.heroes[#out.heroes + 1], bySub[id] = h, h
            for _, nodeID in ipairs(not picker and type(info.subTreeSelectionNodeIDs) == "table" and info.subTreeSelectionNodeIDs or {}) do
                local n = call(C.GetNodeInfo, configID, nodeID)
                if type(n) == "table" and n.isVisible and n.isAvailable then picker = n end
            end
        end
    end
    if picker then
        out.heroNode = picker.ID
        for _, entryID in ipairs(type(picker.entryIDs) == "table" and picker.entryIDs or {}) do
            local entry = call(C.GetEntryInfo, configID, entryID)
            local h = type(entry) == "table" and bySub[entry.subTreeID]
            if h then h.entryID = entryID end
        end
        out.heroState = "choose"
        for _, h in ipairs(out.heroes) do if h.active then out.heroState = "active" end end
    else
        for _, h in ipairs(out.heroes) do h.active = false end
        -- The game shows them locked from one level before.
        local mine = type(UnitLevel) == "function" and UnitLevel("player")
        if #out.heroes > 0 and out.heroLevel and mine == out.heroLevel - 1 then out.heroState = "locked" end
    end
    return bySub
end

local function currencies(C, configID, treeID, out)
    local list = call(C.GetTreeCurrencyInfo, configID, treeID, false)
    out.currency = {}
    local byID = {}
    list = type(list) == "table" and list or {}
    for _, c in ipairs(list) do
        if type(c) == "table" and c.traitCurrencyID then
            out.currency[c.traitCurrencyID] = num(c.quantity, 0)
            byID[c.traitCurrencyID] = c
        end
    end
    -- The game's own order: class points first, then spec points.
    local class, spec = list[1] or {}, list[2] or {}
    out.classCurrency, out.specCurrency = class.traitCurrencyID, spec.traitCurrencyID
    out.points = { class = num(class.quantity, 0), spec = num(spec.quantity, 0), hero = 0 }
    for _, h in ipairs(out.heroes) do
        local c = byID[h.currency] or {}
        h.points, h.spent, h.total = num(c.quantity, 0), num(c.spent, 0), num(c.maxQuantity, 0)
        h.tree.spent = h.spent
        if h.active or out.heroState == "choose" then out.points.hero = math.max(out.points.hero, h.points) end
    end
    out.left = out.points.class + out.points.spec + out.points.hero
    return num(class.spent, 0), num(spec.spent, 0)
end

function RT.Read(configID, unit)
    local C = type(C_Traits) == "table" and C_Traits or nil
    configID = configID or TD.ConfigID()
    if not (C and configID) then return nil end
    local info = call(C.GetConfigInfo, configID)
    local treeID = type(info) == "table" and type(info.treeIDs) == "table" and info.treeIDs[1]
    if not treeID then return nil end
    local spec, specName, specIcon = specID(unit)
    local out = { configID = configID, treeID = treeID, specID = spec, trees = {}, byID = {}, retail = true }
    local bySub = heroes(C, configID, spec, out)
    local classSpent, specSpent = currencies(C, configID, treeID, out)
    local className = type(UnitClass) == "function" and UnitClass(unit or "player") or nil
    if DUI.IsSecret(className) then className = nil end
    local class, own = newTree("class", type(className) == "string" and className), newTree("spec", specName, specIcon)
    class.spent, own.spent = classSpent, specSpent
    out.spent = classSpent + specSpent
    local pending = pendingOf(C, configID)
    local _, _, PICKER = kinds()
    for _, id in ipairs(call(C.GetTreeNodes, treeID) or {}) do
        local n = call(C.GetNodeInfo, configID, id)
        if type(n) == "table" and n.isVisible and n.type ~= PICKER and type(n.posX) == "number" and type(n.posY) == "number" then
            local t
            if n.subTreeID then
                t = bySub[n.subTreeID] and bySub[n.subTreeID].tree
            else
                for _, cost in ipairs(call(C.GetNodeCost, configID, id) or {}) do
                    if cost.ID == out.classCurrency then t = class elseif cost.ID == out.specCurrency then t = own end
                end
            end
            if t then
                local node = readNode(C, configID, id, n, pending)
                t.nodes[#t.nodes + 1] = node
                out.byID[id] = node
            end
        end
    end
    grid(class)
    grid(own)
    out.hero = newTree("hero")
    for _, h in ipairs(out.heroes) do
        grid(h.tree)
        if h.active then out.hero = h.tree; out.spent = out.spent + h.spent end
    end
    if #class.nodes == 0 and #own.nodes == 0 then return out end
    out.trees[1] = class
    if out.heroState then out.trees[2] = out.hero end
    out.trees[#out.trees + 1] = own
    for i, t in ipairs(out.trees) do t.index = i end
    return out
end

-- Why a talent can't be learned yet: the game's own conditions, then the talents
-- above it. One learned one is enough on retail, so several are offered as a choice.
function RT.Missing(node, data)
    local out = {}
    if node.broken then
        out[1] = { text = (not node.edgesMet and TALENT_BUTTON_TOOLTIP_REFUND_INVALID_LINKS_ERROR or TALENT_BUTTON_TOOLTIP_REFUND_INVALID_CONDITIONS_ERROR)
            or DUI.L["What this talent needs was unlearned."], bad = true }
        return out
    end
    if node.rank < node.max then
        for _, text in ipairs(node.rules or {}) do out[#out + 1] = { text = text } end
    end
    if not node.edgesMet and data then
        local names = {}
        for _, src in ipairs(node.tree.nodes) do
            for _, e in ipairs(src.edges) do
                if e.to == node.id and src.rank < src.max then names[#names + 1] = src.name end
            end
        end
        if #names == 1 then
            out[#out + 1] = { text = string.format(DUI.L["Requires %s"], names[1]), name = names[1] }
        elseif #names > 1 then
            out[#out + 1] = { text = string.format(DUI.L["Requires one of: %s"], table.concat(names, ", ")) }
        end
    end
    return #out > 0 and out or nil
end
