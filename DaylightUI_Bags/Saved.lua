-- Saved inventories: each character's bags at logout, their bank whenever it's
-- seen, and the account bank (shared by all characters). The viewer
-- (Viewer.lua) shows them anywhere: your bank away from a banker, your other
-- characters' bags and banks.
--
-- Per character in DB.Character().inventory = { class, spec, money, time, bags, bank,
-- bankTime }; the account bank once in DB.Root().accountBank = { tabs, money,
-- time }. A container is { section, size, family, items }, an item is
-- { link, count, icon, quality, bound, level (gear, retail only) }. Kept short because every character's
-- bank ends up in the saved file.
--
-- Shown through fake container ids starting at Saved.BASE. Items.InfoAt,
-- Items.FreeAt and Bags.Size read those from here, so layout, groups and search
-- work on a saved copy the same as on live bags.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L

local Saved = {}
ns.Saved = Saved

Saved.BASE = 1000            -- first fake container id (real ones are far below)
Saved.view = {}              -- containers being shown, in order
local tipHooked = false      -- the item tooltip counts are hooked once

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

local function bankType(name) return Enum and Enum.BankType and Enum.BankType[name] end

-- Reading the game's containers

-- On retail a link alone can give an old piece's level from before the game scaled it
-- down, so the real one is saved while the item is at hand.
local function levelOf(id, slot, info)
    return DUI.IS_RETAIL and ns.Items.Level(id, slot, info) or nil
end

-- Whether a saved record still says what a slot holds now.
local function same(rec, info, level)
    return type(rec) == "table" and rec[1] == info.hyperlink and rec[2] == (info.stackCount or 1)
        and rec[3] == info.iconFileID and rec[4] == info.quality and rec[5] == (info.isBound and true or nil)
        and (level == nil or rec[6] == level)
end

-- One container as it is now (nil if it has no slots). prev is its last saved
-- copy: records that still match are kept, and a container where nothing
-- changed comes back as that copy, so a save after loot or a sale makes no new
-- tables for what stayed.
local function read(id, section, prev)
    local size = ns.Bags.NumSlots(id)
    if type(size) ~= "number" or size <= 0 then return nil end
    local _, family = call(C_Container.GetContainerNumFreeSlots, id)
    family = type(family) == "number" and family ~= 0 and family or nil
    local old = type(prev) == "table" and prev.section == section and prev.size == size and prev.family == family
        and type(prev.items) == "table" and prev.items or nil
    local items = not old and {} or nil
    for slot = 1, size do
        local info = ns.Items.InfoAt(id, slot)
        local has = type(info) == "table" and info.iconFileID
        local rec = old and old[slot]
        local level = has and levelOf(id, slot, info) or nil
        if items then
            if has then
                items[slot] = (rec and same(rec, info, level)) and rec
                    or { info.hyperlink, info.stackCount or 1, info.iconFileID, info.quality, info.isBound and true or nil, level }
            end
        elseif (has and not same(rec, info, level)) or (not has and rec ~= nil) then
            -- The first change: what came before it is kept as it was.
            items = {}
            for s = 1, slot - 1 do items[s] = old[s] end
            if has then
                items[slot] = { info.hyperlink, info.stackCount or 1, info.iconFileID, info.quality, info.isBound and true or nil, level }
            end
        end
    end
    if not items then return prev end
    return { section = section, size = size, family = family, items = items }
end

-- prev: the list's last saved copy, matched container by container in order.
-- only: the container ids to read, the rest keep their saved copy (nil = all).
local function readList(list, prev, only)
    local out = {}
    prev = type(prev) == "table" and prev or nil
    for _, b in ipairs(list) do
        local was = prev and prev[#out + 1]
        local c = was
        if not (only and was and not only[b.id]) then c = read(b.id, b.section, was) end
        if c then out[#out + 1] = c end
    end
    return out
end

-- A character tab is a bank bag in slot i of the Characterbanktab container.
-- A bought slot with no bag in it reads 0 slots for good, not still arriving.
local function noBag(kind, i)
    local idx = Enum and Enum.BagIndex
    if kind ~= "Character" or not (idx and idx.Characterbanktab) then return false end
    return call(C_Container.HasContainerItem, idx.Characterbanktab, i) ~= true
end

-- What each bank's last whole read saved this visit ({ out, ids }), and the
-- containers with an item whose link or level hadn't loaded yet.
local whole, loading = {}, {}
function Saved.ForgetWhole() wipe(whole); wipe(loading) end

-- Whether a changed tab can be read alone: the saved copy is the one the last
-- read left, with the same tabs at the same sizes.
local function sameTabs(w, list, saved)
    if not w or w.out ~= saved or #w.ids ~= #list then return false end
    for i, b in ipairs(list) do
        if w.ids[i] ~= b.id or saved[i].size ~= ns.Bags.NumSlots(b.id) then return false end
    end
    return true
end

-- An item still loading gives no link, or on retail no level, and no bag event
-- comes when it does. Its tab is read again with the next save.
local function stillLoading(c)
    for _, rec in pairs(c.items) do
        local link = rec[1]
        if type(link) ~= "string" then return true end
        if DUI.IS_RETAIL and rec[6] == nil and C_Item.GetItemInfoInstant then
            local _, _, _, equip, _, class = C_Item.GetItemInfoInstant(link)
            if DUI.LEVEL_CLASSES[class] and equip and not DUI.NO_LEVEL[equip] then return true end
        end
    end
    return false
end

-- A bank's tabs. nil if they can't be read now or haven't all arrived yet:
-- right after BANKFRAME_OPENED the tabs and their slots come in one by one
-- (Bank.Reread). saved is the previous copy. Bought tabs never go away, so a
-- tab list shorter than it is still arriving and never replaces it.
-- changed: the containers that changed since the last read (nil = maybe all).
local function readBank(kind, saved, changed)
    local t = bankType(kind)
    local before = whole[kind]
    whole[kind] = nil      -- set again once this read is whole
    if t == nil or call(C_Bank and C_Bank.CanViewBank, t) ~= true then return nil end
    local tabs = call(C_Bank.FetchPurchasedBankTabData, t)
    tabs = type(tabs) == "table" and tabs or {}
    local list = {}
    for i, tab in ipairs(tabs) do
        local size = type(tab.ID) == "number" and ns.Bags.NumSlots(tab.ID)
        local skip = not (type(size) == "number" and size > 0) and noBag(kind, i)
        if type(tab.ID) == "number" and not skip then list[#list + 1] = { id = tab.ID, section = "bank" } end
    end
    local only
    if changed and sameTabs(before, list, saved) then
        only = {}
        for _, b in ipairs(list) do only[b.id] = changed[b.id] or loading[b.id] or nil end
    end
    local out = readList(list, saved, only)
    if #out == 0 or #out < #list then return nil end         -- a tab still reports 0 slots
    if type(saved) == "table" and #tabs < #saved then return nil end -- tab list not all here
    local ids = {}
    for i, b in ipairs(list) do
        ids[i] = b.id
        if not only or only[b.id] then loading[b.id] = stillLoading(out[i]) or nil end
    end
    whole[kind] = { out = out, ids = ids }
    return out
end

-- Saving

local function mine()
    local c = DUI.DB.Character()
    if type(c.inventory) ~= "table" then c.inventory = {} end
    local inv = c.inventory
    local _, class = UnitClass("player")
    if type(class) == "string" then inv.class = class end
    if DUI.MySpec then inv.spec = DUI.MySpec() end
    return inv
end

-- This character's bank has been seen with slots at some point.
function Saved.HasBank()
    local inv = DUI.DB.CharKey() and DUI.DB.Character().inventory
    return type(inv) == "table" and type(inv.bank) == "table" and #inv.bank > 0
end

-- Bags and gold are saved during play. By PLAYER_LOGOUT the game has already
-- emptied both (every character got saved with no bags and 0 gold), so a read
-- with no bags at all never replaces a saved copy.
function Saved.SaveBags()
    if not DUI.DB.CharKey() then return end
    local c = DUI.DB.Character()
    local bags = readList(ns.Bags.List(), type(c.inventory) == "table" and c.inventory.bags or nil)
    if #bags == 0 then return end
    local inv = mine()
    inv.bags, inv.time = bags, time()
    inv.money = GetMoney and GetMoney() or inv.money
end

-- Saves a while after the last bag change (loot and vendor sales come in
-- bursts), same as Prep: each change restarts the wait. Waits for combat to
-- end, since reading every slot makes a table per item.
local bagsWait = 0   -- waits still running; only the last one to end saves
Saved.BAGS_SETTLE = 2

local function saveIfOn()
    if ns.Viewer.On() then Saved.SaveBags() end
end

-- One fixed function for every wait, so loot and money make no new closures.
local function bagsSettled()
    bagsWait = bagsWait - 1
    if bagsWait > 0 then return end
    bagsWait = 0
    DUI.AfterCombat(saveIfOn, "bags:save")
end

function Saved.SaveBagsSoon()
    bagsWait = bagsWait + 1
    C_Timer.After(Saved.BAGS_SETTLE, bagsSettled)
end

-- Saves whichever banks are visible now (only while one is open).
-- changed: the container ids that changed (nil = read every tab).
function Saved.SaveBank(changed)
    if not DUI.DB.CharKey() then return end
    local inv = mine()
    local now = time()
    local bank = readBank("Character", inv.bank, changed)
    if bank then inv.bank, inv.bankTime = bank, now end
    local account = readBank("Account", Saved.Account() and Saved.Account().tabs, changed)
    if account then
        DUI.DB.Root().accountBank = { tabs = account, time = now,
            money = call(C_Bank.FetchDepositedMoney, bankType("Account")) }
    end
    if bank or account then DUI.Fire("BagsSaved") end
end

-- Once on the next frame, however many times it's asked (a deposit is a burst).
-- changed: the container ids that changed. Asked once without it, every tab is read.
local armed, all = false, false
local named = {}
local function saveBankNow()
    armed = false
    local changed = not all and named or nil
    all = false
    if ns.Bank and ns.Bank.open and ns.Viewer.On() then
        Saved.SaveBank(changed)
    else
        Saved.ForgetWhole()
    end
    wipe(named)
end
function Saved.SaveBankSoon(changed)
    if changed then
        for id in pairs(changed) do named[id] = true end
    else
        all = true
    end
    if armed then return end
    armed = true
    C_Timer.After(0, saveBankNow)
end

function Saved.Start()
    DUI.On("BagsSaved", Saved.ForgetBanks)
    DUI.On("CharacterForgotten", Saved.ForgetCounts)
    if not tipHooked then
        tipHooked = DUI.Tips.OnFill("Item", function(tip, data) DUI.SafeCall(Saved.OnTip, tip, data) end)
    end
    -- Nothing new is saved while the viewer is off (Viewer.On).
    DUI.RegisterEvent("PLAYER_LOGOUT", function()
        if not ns.Viewer.On() then return end
        Saved.SaveBags()
        if ns.Bank and ns.Bank.open then Saved.SaveBank() end
    end)
    -- Each visit to the bank starts with a whole read: anything can have changed
    -- since the last one.
    DUI.RegisterEvent("BANKFRAME_OPENED", Saved.ForgetWhole)
    -- The containers named in this burst. A negative id holds the bank's bags
    -- themselves, so their tabs can all be different.
    local bags, tabsToo = {}, false
    DUI.RegisterEvent("BAG_UPDATE", function(_, bag)
        if type(bag) ~= "number" or bag < 0 then tabsToo = true else bags[bag] = true end
    end)
    -- Items moving in or out of the bags, or the bank while it's open.
    DUI.RegisterEvent("BAG_UPDATE_DELAYED", function()
        Saved.ForgetBags()
        local changed = not tabsToo and next(bags) and bags or nil
        if ns.Viewer.On() then
            Saved.SaveBagsSoon()
            if ns.Bank and ns.Bank.open then Saved.SaveBankSoon(changed) end
        else
            Saved.ForgetWhole()
        end
        wipe(bags)
        tabsToo = false
    end)
    DUI.RegisterEvent("PLAYER_MONEY", function()
        if ns.Viewer.On() then Saved.SaveBagsSoon() end
    end)
    -- Once at login or reload, when the bags are available.
    if ns.Viewer.On() then Saved.SaveBagsSoon() end
end

-- Item counts in tooltips

-- Adds up a list of saved containers by item ID into into[id][field].
local function tally(list, into, field)
    for _, c in ipairs(type(list) == "table" and list or {}) do
        for _, rec in pairs(type(c) == "table" and type(c.items) == "table" and c.items or {}) do
            local link = type(rec) == "table" and rec[1]
            local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
            if id then
                local t = into[id] or {}
                into[id] = t
                t[field] = (t[field] or 0) + (tonumber(rec[2]) or 1)
            end
        end
    end
end

-- The saved counts are made once and again after each save; this character's
-- bags are counted from the bags themselves, again after each change. A bank
-- saved here leaves the other characters' counts as they were.
local saved, bagCounts, others
function Saved.ForgetCounts() saved, others = nil, nil end
function Saved.ForgetBanks() saved = nil end
function Saved.ForgetBags() bagCounts = nil end

-- Everyone else's counts hold while it's the same saved file, character and
-- ruleset (the game can say the ruleset late, and it decides who is listed).
local function othersHold()
    return others and others.chars == DUI.DB.Root().characters and others.own == DUI.DB.CharKey()
        and others.mine == DUI.Alts.Mine()
end

local function savedCounts()
    if saved then return saved end
    if othersHold() then
        saved = { others = others.list, bank = {}, account = {} }
        local inv = others.own and Saved.Of(others.own)
        tally(inv and inv.bank, saved.bank, "n")
        local a = Saved.Account()
        if a then tally(a.tabs, saved.account, "n") end
        return saved
    end
    saved = { others = {}, bank = {}, account = {} }
    for _, c in ipairs(Saved.Characters()) do
        if c.own then
            tally(c.inv and c.inv.bank, saved.bank, "n")
        elseif c.inv then
            local t = {}
            tally(c.inv.bags, t, "bags")
            tally(c.inv.bank, t, "bank")
            saved.others[#saved.others + 1] = { name = c.name, class = c.class, counts = t }
        end
    end
    others = { list = saved.others, chars = DUI.DB.Root().characters, own = DUI.DB.CharKey(), mine = DUI.Alts.Mine() }
    local a = Saved.Account()
    if a then tally(a.tabs, saved.account, "n") end
    return saved
end

local function bagCount(id)
    if not bagCounts then
        bagCounts = {}
        for _, b in ipairs(ns.Bags.List()) do
            local size = ns.Bags.NumSlots(b.id)
            for slot = 1, type(size) == "number" and size or 0 do
                local info = ns.Items.InfoAt(b.id, slot)
                local link = type(info) == "table" and info.hyperlink
                local item = type(link) == "string" and tonumber(link:match("item:(%d+)"))
                if item then bagCounts[item] = (bagCounts[item] or 0) + (tonumber(info.stackCount) or 1) end
            end
        end
    end
    return bagCounts[id] or 0
end

-- "Bags 12 · Bank 40", the words in the label color and the numbers left to
-- the row's own color.
local function where(bags, bank, lab)
    local parts = {}
    if bags > 0 then parts[#parts + 1] = { L["Bags"], bags } end
    if bank > 0 then parts[#parts + 1] = { L["Bank"], bank } end
    local out = ""
    for i, p in ipairs(parts) do
        out = out .. lab .. (i > 1 and " · " or "") .. p[1] .. "|r " .. p[2]
    end
    return out
end

-- Items every character carries, where a list of alts would say nothing.
local NO_COUNTS = {
    [6948] = true, -- Hearthstone
}

-- What the count lines include (Bags > Bank and alts), read as the tooltip
-- fills. A setting never saved reads as its default, which is how it worked
-- before these choices: everything shown.
--   tipBags     "always", "with" (only next to other counts), or "off"
--   tipBank     this character's bank
--   tipAccount  the account bank
--   tipAlts     other characters: "both", "bank", "bags" or "off"
--   tipTotal    the Total line
local function countRules(viewer)
    viewer = type(viewer) == "table" and viewer or {}
    local function pick(v, ok, default) return ok[v] and v or default end
    return {
        bags = pick(viewer.tipBags, { with = true, always = true, off = true }, "always"),
        bank = viewer.tipBank ~= false,
        account = viewer.tipAccount ~= false,
        alts = pick(viewer.tipAlts, { both = true, bank = true, bags = true, off = true }, "both"),
        total = viewer.tipTotal ~= false,
    }
end
Saved.CountRules = countRules

-- The lines for one item: { name, text, class } for a character, or a color
-- in place of the class. Empty when there's nothing to say.
local function countLines(id, viewer, s, own, lab)
    local lines = {}
    local rules = countRules(viewer)
    local bank = rules.bank and s.bank[id] and s.bank[id].n or 0
    local account = rules.account and s.account[id] and s.account[id].n or 0
    local altBags = rules.alts == "both" or rules.alts == "bags"
    local altBank = rules.alts == "both" or rules.alts == "bank"
    local alts = {}
    for _, c in ipairs(s.others) do
        local t = c.counts[id]
        local b = t and altBags and t.bags or 0
        local k = t and altBank and t.bank or 0
        if b > 0 or k > 0 then alts[#alts + 1] = { c = c, bags = b, bank = k } end
    end
    local bags = rules.bags ~= "off" and bagCount(id) or 0
    local any = bank > 0 or account > 0 or #alts > 0 or (rules.bags == "always" and bags > 0)
    if not any then return lines end
    local Tips = DUI.Tips
    local total = bags + bank
    if total > 0 then
        local _, class = UnitClass("player")
        lines[1] = { name = own and own:match("^(.-)%-") or own, text = where(bags, bank, lab), class = class }
    end
    for _, a in ipairs(alts) do
        lines[#lines + 1] = { name = a.c.name, text = where(a.bags, a.bank, lab), class = a.c.class }
        total = total + a.bags + a.bank
    end
    if account > 0 then
        lines[#lines + 1] = { name = L["Account"], text = tostring(account), color = Tips.TEXT }
        total = total + account
    end
    if rules.total then lines[#lines + 1] = { name = L["Total"], text = tostring(total), color = Tips.LABEL } end
    return lines
end

-- The last item's lines. The game fills a shown tooltip again five times a
-- second, and they stay the same until a count, a choice or the label color changes.
local last = {}
local function linesFor(id, viewer, s)
    local v = type(viewer) == "table" and viewer or {}
    local own = DUI.DB.CharKey()
    local lab = DUI.Win.Parts.Hex(DUI.Style.INK.LABEL)
    if last.lines and last.id == id and last.saved == s and last.counts == bagCounts and last.own == own and last.lab == lab
        and last.bags == v.tipBags and last.bank == v.tipBank and last.account == v.tipAccount
        and last.alts == v.tipAlts and last.total == v.tipTotal then
        return last.lines
    end
    last.lines = countLines(id, viewer, s, own, lab)
    last.id, last.saved, last.counts, last.own, last.lab = id, s, bagCounts, own, lab
    last.bags, last.bank, last.account, last.alts, last.total = v.tipBags, v.tipBank, v.tipAccount, v.tipAlts, v.tipTotal
    return last.lines
end

-- How many of an item each character has, under its tooltip: this character's
-- bags and bank, the account bank and every other character, with a total.
-- With "This character's bags" on "With other counts", the bags alone add
-- nothing, since the item is right there in them.
function Saved.OnTip(tip, data)
    if tip ~= GameTooltip or type(data) ~= "table" then return end
    local viewer = ns.Setting("viewer")
    if type(viewer) == "table" and viewer.tipCounts == false then return end
    local id = data.id
    if type(id) ~= "number" or (issecretvalue and issecretvalue(id)) then return end
    if NO_COUNTS[id] then return end
    local lines = linesFor(id, viewer, savedCounts())
    if #lines == 0 then return end
    local Tips, Style = DUI.Tips, DUI.Style
    Tips.Gap()
    for _, line in ipairs(lines) do
        local color = line.color
        if not color then
            -- Read each time, so a changed class color shows on the next fill.
            color = line.shade or {}
            line.shade = color
            color[1], color[2], color[3] = Style.ClassTextColor(line.class)
        end
        Tips.Person(line.name, line.text, color)
    end
    -- No Show here: this runs as one of the item's post-calls, and the game's
    -- ProcessInfo shows the tooltip after all of them. A Show from here built
    -- the rich card in the middle of a refill, before the Tooltip module's
    -- post-call had painted the sell price, so the price was drawn the game's
    -- way and then, a frame later, Daylight UI's (bigger).
    Tips.Flush(tip)
end

-- Who's saved

-- Every character on this ruleset with something saved: { key, name, realm,
-- class, inv }, this realm first, then by name. Includes the current character.
function Saved.Characters()
    local own = DUI.DB.CharKey()
    local realm = own and own:match("%-(.*)$")
    local out = {}
    local chars = DUI.DB.Root().characters
    local function add(key, inv, class)
        local name, r = key:match("^(.-)%-(.*)$")
        out[#out + 1] = { key = key, name = name or key, realm = r or "", class = class, inv = inv, own = key == own }
    end
    for key, c in pairs(type(chars) == "table" and chars or {}) do
        local inv = type(c) == "table" and c.inventory
        if key ~= own and type(inv) == "table" and (inv.bags or inv.bank) and DUI.Alts.Reachable(key) then
            add(key, inv, inv.class)
        end
    end
    -- Always include the current character (to switch back to), saved or not.
    -- On a first session nothing is saved until a banker visit or logout.
    if own then
        local _, class = UnitClass("player")
        add(own, Saved.Of(own), type(class) == "string" and class or nil)
    end
    table.sort(out, function(a, b)
        local ah, bh = a.realm == realm, b.realm == realm
        if ah ~= bh then return ah end
        if a.realm ~= b.realm then return a.realm < b.realm end
        return a.name < b.name
    end)
    return out
end

-- A character's saved inventory, or nil.
function Saved.Of(key)
    local chars = DUI.DB.Root().characters
    local c = type(chars) == "table" and chars[key]
    return type(c) == "table" and type(c.inventory) == "table" and c.inventory or nil
end

function Saved.Account()
    local a = DUI.DB.Root().accountBank
    return type(a) == "table" and type(a.tabs) == "table" and a or nil
end

-- Showing one (fake ids read the same way as the game's containers)

function Saved.Is(id) return type(id) == "number" and id >= Saved.BASE end

-- The containers to show (a saved list, or nil for none).
function Saved.Show(list)
    Saved.view = type(list) == "table" and list or {}
end

-- The shown list in the shape a slot set expects.
function Saved.List()
    local out = {}
    for i, c in ipairs(Saved.view) do out[#out + 1] = { id = Saved.BASE + i, section = c.section or "bags" } end
    return out
end

local function container(id) return Saved.view[id - Saved.BASE] end

function Saved.Size(id)
    local c = container(id)
    return c and type(c.size) == "number" and c.size or 0
end

-- Free slots and bag family, like GetContainerNumFreeSlots.
function Saved.Free(id)
    local c = container(id)
    if not c then return 0, 0 end
    local used = 0
    for _ in pairs(c.items or {}) do used = used + 1 end
    return math.max(0, (c.size or 0) - used), c.family or 0
end

-- A saved item as a ContainerItemInfo table (built once per item).
local infos = setmetatable({}, { __mode = "k" })
function Saved.Info(id, slot)
    local c = container(id)
    local rec = c and c.items and c.items[slot]
    if type(rec) ~= "table" then return nil end
    local info = infos[rec]
    if not info then
        local link = rec[1]
        info = { hyperlink = link, stackCount = rec[2] or 1, iconFileID = rec[3], quality = rec[4], isBound = rec[5] == true,
                 itemLevel = rec[6],
                 itemID = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil }
        infos[rec] = info
    end
    return info
end
