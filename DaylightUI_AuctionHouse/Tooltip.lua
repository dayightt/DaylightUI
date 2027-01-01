-- The price lines on item tooltips: what the cheapest one cost when it was last
-- seen at the Auction House, its usual price, and how old that is. An
-- enchanter also sees what gear is worth disenchanted. A stack is
-- priced whole, one item with Shift, as the vendor line, and a stack's label
-- says how many. Nothing for an item never seen.
--
-- The lines are added here rather than by the Tooltip module, so they show
-- with that module off too. The game fills an item tooltip again every 0.2 s
-- (cleared, then every post-call), so each fill adds them again with no memory
-- of the last one, and nothing here shows, hides or hooks a tooltip.

local _, ns = ...
local DUI = DaylightUI
local L = ns.L

local Tooltip = {}
ns.Tooltip = Tooltip

-- A value from the game, or nil when it reads secret.
local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- The item as a link or an item ID: the data's link, else the tooltip's own
-- item, else the data's ID.
-- A recipe's tooltip holds the item it makes, and its link can name that
-- item instead of the recipe: a link that isn't the data's own item gives way
-- to the data's ID, or the recipe showed the crafted item's price.
local function itemOf(tip, data)
    local id = type(data) == "table" and plain(data.id) or nil
    if type(id) ~= "number" then id = nil end
    local function own(link)
        if type(link) ~= "string" then return nil end
        local linked = tonumber(link:match("item:(%d+)"))
        if id and linked and linked ~= id then return nil end
        return link
    end
    local link = own(type(data) == "table" and plain(data.hyperlink) or nil)
    if link then return link end
    if type(tip.GetItem) == "function" then
        local _, got = tip:GetItem()
        got = own(plain(got))
        if got then return got end
    end
    return id
end

-- True when the tooltip already has this row, both sides: the post-calls can
-- run twice over one fill, and the lines go in once. The label alone isn't
-- enough, as Auctionator names its own line "Auction" too.
local function textOf(fs)
    return fs and fs.GetText and plain(fs:GetText()) or nil
end

local function hasLine(tip, name, row)
    local n = plain(tip:NumLines())
    if type(n) ~= "number" then return false end
    for i = 1, n do
        if textOf(_G[name .. "TextLeft" .. i]) == row[1]
            and (row[2] == nil or textOf(_G[name .. "TextRight" .. i]) == row[2]) then
            return true
        end
    end
    return false
end

-- A tooltip switch from the options; on until the settings are read.
local function on(key)
    return not (ns.Setting and ns.Setting(key) == false)
end

-- The last answer of Tooltip.Lines and what it was for. The game fills an item
-- tooltip again every 0.2 s, so the same rows come back until the item, Shift,
-- the stack, a setting, the second or a stored price changes.
local memo = {}

local function remembered(link, held, stack, rkey, now, s, u, a)
    local m = memo
    return m.rows ~= nil and m.link == link and m.held == held and m.stack == stack and m.rkey == rkey
        and m.now == now and m.version == ns.Store.version and m.s == s and m.u == u and m.a == a
end

-- The lines for `link`, as { left, right, leftInk, rightInk } rows, or nil
-- when there's no price. held: Shift is down; stack: how many the tooltip
-- stands for. Kept apart from the tooltip so the options page can show it.
-- Read the rows, never change them: the same table may come back next time.
function Tooltip.Lines(link, held, stack)
    local rkey = ns.Ruleset.Key()
    if not rkey then return nil end
    held = held and true or false
    local now = ns.Game.Now()
    local s, u, a = on("tooltipStack"), on("tooltipUsual"), on("tooltipAge")
    if remembered(link, held, stack, rkey, now, s, u, a) then return memo.rows end
    local rows = Tooltip.Read(link, held, stack, rkey, now)
    -- Only an answer with a price is kept: a missing one may come once the item loads.
    if rows then
        memo.link, memo.held, memo.stack, memo.rkey, memo.now = link, held, stack, rkey, now
        memo.version, memo.s, memo.u, memo.a, memo.rows = ns.Store.version, s, u, a, rows
    end
    return rows
end

function Tooltip.Read(link, held, stack, rkey, now)
    local key, _, unplaced = ns.Items.Key(link)
    -- A random-suffix item whose suffix hasn't been seen at the AH: the plain
    -- item's price is another roll's, so nothing.
    if not key or unplaced then return nil end
    local min = ns.Store.Min(rkey, key)
    if not min then return nil end
    local usual = ns.Store.Market(rkey, key, now)
    local seenAt = ns.Store.SeenAt(rkey, key)
    local wholeStack = on("tooltipStack")
    -- The whole stack at rest and one item with Shift, as the game's own vendor
    -- price line does, so the two lines always speak of the same amount.
    local isStack = type(stack) == "number" and stack > 1
    local count = (wholeStack and not held and isStack) and stack or 1
    local INK = DUI.Style.INK
    -- A stack's price names its count: another addon's line for the same item
    -- may price one. With Shift both lines price one item and read plain, as
    -- the Vendor line does. "each" stays only when the stack switch is off and
    -- the Vendor line above still prices the whole stack.
    local function label(word, stackOf, each)
        if count > 1 then return string.format(stackOf, count) end
        return (isStack and not held) and each or word
    end
    local rows = {}
    rows[1] = { label(L["Auction"], L["Auction, stack of %d"], L["Auction, each"]),
        DUI.Widgets.Money(min * count), INK.TEXT, INK.VALUE }
    if usual and on("tooltipUsual") then
        rows[#rows + 1] = { label(L["Usual"], L["Usual, stack of %d"], L["Usual, each"]),
            DUI.Widgets.Money(usual * count), INK.LABEL, INK.VALUE }
    end
    local last = {}
    if on("tooltipAge") then
        last[1] = string.format(L["Seen %s ago"], ns.Ago(type(seenAt) == "number" and now - seenAt or nil))
    end
    if wholeStack and count > 1 then
        last[#last + 1] = L["Shift: one item"]
    end
    if last[1] then rows[#rows + 1] = { table.concat(last, "  ·  "), nil, INK.LABEL } end
    return rows
end

-- The tooltip's own text lines, from the fill's data when it has them, else
-- from the drawn left texts. Secret ones are skipped.
local scratch = {}
local function textLines(tip, name, data)
    local out = wipe(scratch)
    local lines = type(data) == "table" and plain(data.lines) or nil
    if type(lines) == "table" then
        for _, line in ipairs(lines) do
            local text = type(line) == "table" and plain(line.leftText) or nil
            if type(text) == "string" then out[#out + 1] = text end
        end
        if out[1] then return out end
    end
    local n = plain(tip:NumLines())
    if type(n) ~= "number" then return out end
    for i = 1, n do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs.GetText and plain(fs:GetText())
        if type(text) == "string" then out[#out + 1] = text end
    end
    return out
end

-- Bundle lines such as "- 20 Peacebloom" (a Waylaid Crate's use text lists
-- the bundles that fill it, one per line). Color codes are dropped and an
-- "x" after the count is allowed, as some languages write "20 x Name".
local function bundlesIn(text, found)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    for piece in (text .. "\n"):gmatch("([^\n]*)\n") do
        local count, item = piece:match("^%s*%-%s*(%d+)%s*[xX\195\151]?%s+(.-)%s*$")
        if count and item ~= "" then
            found[#found + 1] = { count = tonumber(count), name = item }
        end
    end
end

function Tooltip.Bundles(lines)
    local found = {}
    for _, text in ipairs(lines) do
        -- Every bundle line has a dash, so a line without one is never taken apart.
        if string.find(text, "-", 1, true) then bundlesIn(text, found) end
    end
    return found
end

-- The itemID for a bundle's name: the game's cache first, then the names the
-- Buy page has already gathered.
local function idOfName(itemName)
    local id = ns.Items.IDByName(itemName)
    if id then return id end
    return ns.BuyPage and ns.BuyPage.IndexFind(itemName) or nil
end

-- What each bundle costs at its last seen price, the cheapest total on the
-- heading row. Nil unless at least one bundle names an item the game knows,
-- so a "- 3 ..." line in some other item's text adds nothing.
local function anyDash(lines)
    for _, text in ipairs(lines) do
        if string.find(text, "-", 1, true) then return true end
    end
    return false
end

function Tooltip.FillLines(lines)
    local rkey = ns.Ruleset.Key()
    if not rkey then return nil end
    if not anyDash(lines) then return nil end   -- most items: nothing to take apart
    local bundles = Tooltip.Bundles(lines)
    if not bundles[1] then return nil end
    local INK = DUI.Style.INK
    local rows, cheapest, known = {}, nil, false
    for _, b in ipairs(bundles) do
        local id = idOfName(b.name)
        if id then known = true end
        local key = id and ns.Items.Key(id)
        local min = key and ns.Store.Min(rkey, key)
        local label = b.count .. " " .. b.name
        if min then
            local total = min * b.count
            if not cheapest or total < cheapest then cheapest = total end
            rows[#rows + 1] = { label, DUI.Widgets.Money(total), INK.TEXT, INK.VALUE }
        else
            rows[#rows + 1] = { label, L["no price yet"], INK.TEXT, INK.OFF }
        end
    end
    if not known then return nil end
    table.insert(rows, 1, { L["Cheapest to fill"],
        cheapest and DUI.Widgets.Money(cheapest) or L["no price yet"],
        INK.LABEL, cheapest and INK.VALUE or INK.OFF })
    return rows
end

-- The Disenchant row for an enchanter: what the item's materials sell for on
-- average. Nil for other characters and for what can't be disenchanted.
-- The same table comes back each time: read it, never keep it.
local deRow = {}
function Tooltip.DisenchantLine(link)
    if not on("tooltipDisenchant") or not ns.Disenchant.Known() then return nil end
    local value, missing = ns.Disenchant.Value(link)
    if not (value or missing) then return nil end
    local INK = DUI.Style.INK
    deRow[1], deRow[3] = L["Disenchant@@value"], INK.TEXT
    deRow[2] = value and DUI.Widgets.Money(value) or L["no price yet"]
    deRow[4] = value and INK.VALUE or INK.OFF
    return deRow
end

local function addRow(tip, r)
    local a, b = r[3], r[4]
    if r[2] then
        tip:AddDoubleLine(r[1], r[2], a[1], a[2], a[3], b[1], b[2], b[3])
    else
        tip:AddLine(r[1], a[1], a[2], a[3])
    end
end

-- extra: one more row, put before a closing note (the price's age) so the
-- prices stay together.
local function addRows(tip, rows, extra)
    for i, r in ipairs(rows) do
        if extra and i == #rows and not r[2] then
            addRow(tip, extra)
            extra = nil
        end
        addRow(tip, r)
    end
    if extra then addRow(tip, extra) end
end

local function addLines(tip, data)
    if ns.mogul or not on("tooltip") then return end
    local name = tip.GetName and tip:GetName()
    if type(name) ~= "string" then return end
    local link = itemOf(tip, data)
    if link == nil then return end
    local fill = Tooltip.FillLines(textLines(tip, name, data))
    local rows = Tooltip.Lines(link, IsShiftKeyDown and IsShiftKeyDown(), ns.Items.StackCount(tip))
    local de = Tooltip.DisenchantLine(link)
    if de and hasLine(tip, name, de) then de = nil end
    if rows and not hasLine(tip, name, rows[1]) then
        addRows(tip, rows, de)
    elseif de then
        addRow(tip, de)
    end
    if fill and not hasLine(tip, name, fill[1]) then addRows(tip, fill) end
end

-- What one of an item costs at its cheapest: the Auction House price the
-- profession window uses, or what a vendor sells it for.
local function cheapest(itemID)
    local best = ns.Bridge.Item(itemID)
    local vendor = ns.Vendor.Price(itemID)
    if vendor and (not best or vendor < best) then best = vendor end
    return best
end

-- A recipe's reagents, once per recipe: a schematic never changes. A spell
-- that isn't a recipe has no reagent slots, so it gets nothing.
local recipes = {}

local function reagentsOf(spellID)
    local hit = recipes[spellID]
    if hit ~= nil then return hit or nil end
    local TS = C_TradeSkillUI
    local s = TS and TS.GetRecipeSchematic and TS.GetRecipeSchematic(spellID, false)
    local out = { mats = {} }
    for _, slot in ipairs(type(s) == "table" and type(s.reagentSlotSchematics) == "table" and s.reagentSlotSchematics or {}) do
        local first = type(slot.reagents) == "table" and slot.reagents[1]
        local itemID = type(first) == "table" and plain(first.itemID)
        if type(itemID) == "number" and slot.required ~= false and slot.hiddenInCraftingForm ~= true then
            out.mats[#out.mats + 1] = { itemID = itemID, need = plain(slot.quantityRequired) or 1 }
        end
    end
    local kinds = Enum and Enum.TradeskillRecipeType
    out.enchant = type(s) == "table" and kinds ~= nil and s.recipeType == kinds.Enchant
    recipes[spellID] = out.mats[1] and out or false
    return out.mats[1] and out or nil
end

-- "Enchant cost" (or "Cost to make") for a recipe: every reagent at its
-- cheapest known price. A reagent with no price yet is named under it, and
-- the total waits for it, since a part of the cost would read as the whole.
function Tooltip.CostLines(spellID)
    local r = reagentsOf(spellID)
    if not (r and ns.Ruleset.Key()) then return nil end
    local INK = DUI.Style.INK
    local sum, missing = 0, {}
    for _, m in ipairs(r.mats) do
        local each = cheapest(m.itemID)
        if each then
            sum = sum + each * m.need
        else
            local name = C_Item and C_Item.GetItemNameByID and plain(C_Item.GetItemNameByID(m.itemID))
            missing[#missing + 1] = type(name) == "string" and name ~= "" and name or string.format(L["Item %d"], m.itemID)
        end
    end
    local label = r.enchant and L["Enchant cost"] or L["Cost to make"]
    if not missing[1] then
        return { { label, DUI.Widgets.Money(math.floor(sum + 0.5)), INK.TEXT, INK.VALUE } }
    end
    return {
        { label, L["no price yet"], INK.TEXT, INK.OFF },
        { string.format(L["No price yet for %s"], table.concat(missing, ", ")), nil, INK.LABEL },
    }
end

local function addCost(tip, data)
    if ns.mogul or not on("tooltip") then return end
    local name = tip.GetName and tip:GetName()
    local id = type(data) == "table" and plain(data.id) or nil
    if type(name) ~= "string" or type(id) ~= "number" then return end
    local rows = Tooltip.CostLines(id)
    if rows and not hasLine(tip, name, rows[1]) then addRows(tip, rows) end
end

-- The spell post-call: a recipe linked in chat, or hovered.
function Tooltip.OnSpell(tip, data)
    if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
    if tip.IsForbidden and tip:IsForbidden() then return end
    ns.SafeCall(addCost, tip, data)
end

-- The post-call: the two item tooltips, never a compare or a forbidden one.
function Tooltip.OnItem(tip, data)
    if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
    if tip.IsForbidden and tip:IsForbidden() then return end
    ns.SafeCall(addLines, tip, data)
end

-- Registered at load: the Tooltip module loads after this addon, so its own
-- post-calls (the rich card reading other addons' lines) run after these.
if DUI.Tips.OnFill("Item", Tooltip.OnItem) then
    DUI.Tips.OnFill("Spell", Tooltip.OnSpell)
end

-- What the game's own Auction House adds under an auction's item tooltip:
-- who sells it, how long it has left, and whether you hold its bid.
-- Added to tip after the item's own lines. a: owners (names; "player" is you), totalOwners, timeLeft (the band),
-- auctionID and bidder (gear's high bidder, a GUID).
Tooltip.LEFT = { [0] = L["Under 30 minutes"], [1] = L["30 minutes to 2 hours"],
    [2] = L["2 to 12 hours"], [3] = L["Over 12 hours"] }
Tooltip.SHOWN_SELLERS = 3

local function isMe(guid)
    local me = UnitGUID and UnitGUID("player")
    if issecretvalue and (issecretvalue(me) or issecretvalue(guid)) then return false end
    return me ~= nil and guid == me
end

-- You bid on it and someone has bid more: it's in your bids, not held by you.
local function outbid(a)
    if not (a.auctionID and a.bidder) or isMe(a.bidder) then return false end
    for _, b in ipairs(ns.Post.MyBids() or {}) do
        if b.auctionID == a.auctionID then return true end
    end
    return false
end

function Tooltip.AuctionLines(tip, a)
    local Tips = DUI.Tips
    if not (Tips and tip and type(a) == "table") then return end
    Tips.Clear()
    local owners = type(a.owners) == "table" and a.owners or (a.owner and { a.owner }) or {}
    local names = {}
    for i = 1, math.min(#owners, Tooltip.SHOWN_SELLERS) do
        names[i] = owners[i] == "player" and L["You"] or tostring(owners[i])
    end
    local more = math.max(0, (tonumber(a.totalOwners) or #owners) - #names)
    Tips.Gap()
    if #names > 0 then
        local list = table.concat(names, ", ")
        if more > 0 then list = string.format(L["%s and %d more"], list, more) end
        Tips.Line(#names + more > 1 and L["Sellers"] or L["Seller"], list)
    end
    local left = Tooltip.LEFT[a.timeLeft]
    if left then Tips.Line(L["Time left@@auction"], left, a.timeLeft == 0 and Tips.WARN or nil) end
    if a.bidder and isMe(a.bidder) then
        Tips.Text(L["You're the highest bidder"], Tips.GOOD)
    elseif outbid(a) then
        Tips.Text(L["You've been outbid"], Tips.BAD)
    end
    Tips.Flush(tip)
end
