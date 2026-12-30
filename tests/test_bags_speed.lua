local stub = require("stub")
local BW = require("bagworld")

-- Work the bags skip when nothing they read has changed: the bank read again per
-- click, the bag read again per sale, and the counts under an item's tooltip. Each
-- test counts the waste, and checks what the player sees still follows the game.
local world, setup, login, open = BW.world, BW.setup, BW.login, BW.open

local function item(id, count, quality)
    return { iconFileID = 100 + id, stackCount = count or 1, quality = quality or 1, hyperlink = "|Hitem:" .. id .. "|h", itemID = id }
end

-- A bank with two character tabs (6 and 7) and an account tab (12).
local function bankLogin(game)
    stub.Load({ bags = true, game = game, before = function()
        setup()
        _G.Enum.BankType = { Character = 0, Account = 2 }
        _G.Enum.BagIndex = { Characterbanktab = -8, CharacterBankTab_1 = 6 }
        world.sizes[6], world.sizes[7], world.sizes[12] = 8, 4, 10
        world.items[6] = { [1] = item(61, 3) }
        world.items[7] = {}
        world.items[12] = { [2] = item(121) }
        local tabs = { [0] = { { ID = 6 }, { ID = 7 } }, [2] = { { ID = 12 } } }
        _G.C_Bank = {
            CanViewBank = function(t) return tabs[t] ~= nil end,
            FetchPurchasedBankTabData = function(t) return tabs[t] end,
            FetchNumPurchasedBankTabs = function(t) return #tabs[t] end,
            FetchMaxNumBankTabs = function() return 6 end,
            CloseBankFrame = function() end,
            CanPurchaseBankTab = function() return false end,
            FetchNextPurchasableBankTabData = function() return { tabCost = 1 } end,
            DoesBankTypeSupportMoneyTransfer = function(t) return t == 2 end,
            FetchDepositedMoney = function() return 5000 end,
            CanDepositMoney = function() return true end,
            CanWithdrawMoney = function() return true end,
            DoesBankTypeSupportAutoDeposit = function(t) return t == 0 end,
        }
        _G.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
        C_Item.DoesItemExist = function() return true end
        C_Item.IsBoundToAccountUntilEquip = function() return false end
        local frame = CreateFrame("Frame", "BankFrame", UIParent)
        frame.BankPanel = CreateFrame("Frame", nil, frame)
        function frame.BankPanel:SetBankType(t) self.bankType = t end
        function frame.BankPanel:GetActiveBankType() return self.bankType end
        frame:Hide()
    end })
    stub.RunTimers()
    DaylightUI:Set("Bags", "view", "grid")
    DaylightUI:Set("Bags", "bank.view", "grid")
    stub.RunTimers()
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    return stub.bags
end

-- Runs fn and returns how many slots each container had read while the bank was
-- being saved (the bank's own window reads slots too).
local function savedReads(ns, fn)
    local reads, inside = {}, false
    local save, info = ns.Saved.SaveBank, C_Container.GetContainerItemInfo
    ns.Saved.SaveBank = function(...)
        inside = true
        save(...)
        inside = false
    end
    C_Container.GetContainerItemInfo = function(bag, slot)
        if inside then reads[bag] = (reads[bag] or 0) + 1 end
        return info(bag, slot)
    end
    fn()
    stub.RunTimers()
    ns.Saved.SaveBank, C_Container.GetContainerItemInfo = save, info
    return reads
end

local function changed(...)
    for _, bag in ipairs({ ... }) do stub.FireEvent("BAG_UPDATE", bag) end
    stub.FireEvent("BAG_UPDATE_DELAYED")
end

local function bankOf() return DaylightUI.DB.Character().inventory.bank end
local function linkAt(tab, slot) local r = tab.items[slot]; return r and r[1] end

for _, game in ipairs({ "forever", "retail" }) do
    local g = game == "retail" and "retail" or nil
    T.test("bags speed (" .. game .. "): a deposit reads only the bank tab it went into", function()
        local ns = bankLogin(g)
        T.eq(#bankOf(), 2, "both tabs saved on opening")
        world.items[6][2] = item(62)
        local reads = savedReads(ns, function() changed(0, 6) end)
        T.truthy((reads[6] or 0) > 0, "the changed tab is read")
        T.isnil(reads[7], "the other tab is not")
        T.isnil(reads[12], "nor the account bank")
        T.eq(linkAt(bankOf()[1], 2), "|Hitem:62|h", "and the deposit is saved")
        T.eq(linkAt(bankOf()[1], 1), "|Hitem:61|h")
        T.eq(linkAt(DaylightUI.DB.Root().accountBank.tabs[1], 2), "|Hitem:121|h", "the account bank kept")
        -- Loot with the bank open: no tab at all.
        reads = savedReads(ns, function() changed(0) end)
        T.isnil(next(reads), "loot reads no bank tab")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("bags speed: several tabs changed at once are all saved, and an unclear change reads everything", function()
    local ns = bankLogin()
    world.items[7][1], world.items[12][3] = item(71), item(122)
    world.items[6][1] = nil
    -- Three bursts before the next frame.
    local reads = savedReads(ns, function() changed(7); changed(12, 0); changed(6) end)
    T.eq(reads[6], 8); T.eq(reads[7], 4); T.eq(reads[12], 10, "each read once")
    T.isnil(linkAt(bankOf()[1], 1), "taken out")
    T.eq(linkAt(bankOf()[2], 1), "|Hitem:71|h")
    T.eq(linkAt(DaylightUI.DB.Root().accountBank.tabs[1], 3), "|Hitem:122|h")
    -- No container named, or one that holds the bank's own bags.
    world.items[7][2] = item(72)
    stub.FireEvent("BAG_UPDATE_DELAYED"); stub.RunTimers()
    T.eq(linkAt(bankOf()[2], 2), "|Hitem:72|h", "no name: all read")
    world.items[7][3] = item(73)
    changed(-8); stub.RunTimers()
    T.eq(linkAt(bankOf()[2], 3), "|Hitem:73|h", "a bank bag swapped: all read")
    -- A tab that got bigger, with only another one named.
    world.sizes[7], world.items[7][6] = 6, item(76)
    changed(6); stub.RunTimers()
    T.eq(bankOf()[2].size, 6)
    T.eq(linkAt(bankOf()[2], 6), "|Hitem:76|h", "a new size: read whole")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags speed: a new visit reads the whole bank, and an item still loading is read again", function()
    local ns = bankLogin()
    world.items[7][1] = { iconFileID = 7, stackCount = 1, quality = 1 }   -- its link isn't here yet
    changed(7); stub.RunTimers()
    T.isnil(linkAt(bankOf()[2], 1))
    world.items[7][1] = item(71)                                       -- and comes with no event
    local reads = savedReads(ns, function() changed(0) end)
    T.eq(linkAt(bankOf()[2], 1), "|Hitem:71|h", "read again with the next save")
    T.isnil(reads[6], "the loaded tab is left alone")
    stub.FireEvent("BANKFRAME_CLOSED"); stub.RunTimers()
    world.items[6][5] = item(65)
    stub.FireEvent("BANKFRAME_OPENED"); stub.RunTimers()
    T.eq(linkAt(bankOf()[1], 5), "|Hitem:65|h", "what changed between visits is there")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The tooltip's lines as "left right", without color codes.
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function tipRows(ns, id)
    local out, one, two = {}, GameTooltip.AddLine, GameTooltip.AddDoubleLine
    GameTooltip.AddLine = function(_, text) out[#out + 1] = plain(text) end
    GameTooltip.AddDoubleLine = function(_, l, r) out[#out + 1] = plain(l) .. " " .. plain(r) end
    ns.Saved.OnTip(GameTooltip, { id = id })
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = one, two
    return table.concat(out, "\n")
end

-- Another character with 7 of item 61 in its bags.
local function addAlt(ns)
    local real, calls = ns.Saved.Characters, { n = 0 }
    ns.Saved.Characters = function()
        calls.n = calls.n + 1
        local out = real()
        out[#out + 1] = { key = "Mule-Realm", name = "Mule", class = "MAGE",
            inv = { bags = { { section = "bags", size = 8, items = { { "|Hitem:61|h", 7 } } } } } }
        return out
    end
    ns.Saved.ForgetCounts()
    return calls
end

T.test("bags speed: a deposit doesn't count every other character again", function()
    local ns = bankLogin()
    local calls = addAlt(ns)
    T.truthy(tipRows(ns, 61):find("Bank 3", 1, true), "this character's bank")
    T.eq(calls.n, 1)
    world.items[6][1] = item(61, 9)
    changed(6); stub.RunTimers()
    local text = tipRows(ns, 61)
    T.truthy(text:find("Bank 9", 1, true), "the new count: " .. text)
    T.truthy(text:find("Mule Bags 7", 1, true), "the other character still there")
    T.truthy(text:find("Total 16", 1, true))
    T.eq(calls.n, 1, "the other characters counted once")
    DaylightUI.Fire("CharacterForgotten", "Mule-Realm")
    tipRows(ns, 61)
    T.eq(calls.n, 2, "one removed: counted again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags speed: a shown item's count lines are built once, and follow every change", function()
    local ns = bankLogin()
    addAlt(ns)
    local first = tipRows(ns, 61)
    local built, real = 0, _G.UnitClass
    _G.UnitClass = function(...)
        -- Only the count lines' own question: the tooltip asks for its own reasons too.
        if debug.getinfo(2, "S").source:find("Saved.lua", 1, true) then built = built + 1 end
        return real(...)
    end
    for _ = 1, 5 do T.eq(tipRows(ns, 61), first, "the same lines") end
    T.eq(built, 0, "nothing built again")
    _G.UnitClass = real
    -- Looted one, then a choice changed, then another item.
    world.items[0][3] = item(61, 2)
    changed(0)
    T.truthy(tipRows(ns, 61):find("Bags 2 · Bank 3", 1, true), "the bags' new count")
    ns.module.db.viewer.tipAlts = "off"
    T.falsy(tipRows(ns, 61):find("Mule", 1, true), "other characters off")
    ns.module.db.viewer.tipAlts = nil
    T.truthy(tipRows(ns, 61):find("Mule", 1, true), "and on")
    T.truthy(tipRows(ns, 121):find("Account 1", 1, true), "another item's own lines")
    T.eq(tipRows(ns, 999), "", "nothing to say about an item nobody has")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Counts reads of each slot while fn runs. Returns the total and the most any one had.
local function slotReads(fn)
    local total, most, per = 0, 0, {}
    local info = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bag, slot)
        local k = bag .. ":" .. slot
        total, per[k] = total + 1, (per[k] or 0) + 1
        most = math.max(most, per[k])
        return info(bag, slot)
    end
    fn()
    C_Container.GetContainerItemInfo = info
    return total, most
end

T.test("bags speed: gold and currency read no bag slot, and the footer reads each slot once", function()
    local ns = login()
    local f = open(ns)
    DaylightUI.DB.General().motion = false
    DaylightUI:Set("Bags", "markCheapJunk", true)
    stub.RunTimers()
    world.bind["|Hitem:2|h"] = 0        -- its price is known
    C_Container.UseContainerItem = function() end
    stub.FireEvent("MERCHANT_SHOW"); stub.RunTimers()
    local old = _G.GetMoney
    _G.GetMoney = function() return 700 end
    local reads = slotReads(function()
        stub.FireEvent("PLAYER_MONEY")
        stub.FireEvent("CURRENCY_DISPLAY_UPDATE")
    end)
    T.eq(reads, 0, "no slot read for gold")
    T.truthy(f.money:GetText():find("700", 1, true), "the new gold shows: " .. f.money:GetText())
    local _, most = slotReads(function() ns.Window.UpdateFooter(f) end)
    T.eq(most, 1, "each slot read once for the whole footer")
    T.eq(f.cheapest, ns.Bags.buttons[0][2], "the gray item is marked")
    -- Sold in the same frame: the next look sees it gone.
    world.items[0][2] = nil
    ns.Window.UpdateFooter(f)
    T.isnil(f.cheapest, "gone from the bag, gone from the footer")
    _G.GetMoney = old
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Slot 4 of the backpack needs a level or skill while need.red is set.
local function tintLogin()
    local ns = login()
    local RED, WHITE = { r = 1, g = 0.125, b = 0.125 }, { r = 1, g = 1, b = 1 }
    local need = { red = true }
    C_Item.GetItemInfoInstant = function() return 1, "Armor", "Cloth", "", 1, 4, 1 end
    C_Item.IsEquippableItem = function() return true end
    C_Item.GetItemSpell = function() return nil end
    _G.C_TooltipInfo = { GetBagItem = function(bag, slot)
        return { lines = { { leftText = "Item", leftColor = WHITE },
            { leftText = "Requires Level 20", leftColor = need.red and bag == 0 and slot == 4 and RED or WHITE } } }
    end }
    _G.C_SkillInfo = { GetNumSkillLines = function() return 5 end }
    local f = open(ns)
    local bad = ns.Bags.buttons[0][4]
    T.truthy(bad.dluiUnusable, "red to begin with")
    f:Hide()
    stub.RunTimers()
    return ns, f, bad, need
end

local function skillUp() stub.FireEvent("SKILL_LINES_CHANGED"); stub.RunTimers() end

T.test("bags speed: a skill point with the bag closed reads no slot, and it's right when opened", function()
    local ns, f, bad, need = tintLogin()
    need.red = false
    T.eq(slotReads(function() skillUp(); skillUp(); skillUp() end), 0, "closed: nothing read")
    f:Show()
    T.falsy(bad.dluiUnusable, "opened: usable now")
    -- Open, it still follows at once.
    need.red = true
    ns.Items.ForgetUsable()
    skillUp()
    T.truthy(bad.dluiUnusable, "open: red the moment it changes")
    _G.C_TooltipInfo, _G.C_SkillInfo = nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags speed: the closed bag's red is done quietly, and right when it opens in a fight", function()
    local ns, f, bad, need = tintLogin()
    need.red = false
    skillUp()
    local w = ns.Prep.worker
    stub.Advance(ns.Prep.SETTLE)
    for _ = 1, 500 do
        if not w:IsShown() then break end
        stub.RunOnUpdate(w, 0.016)
    end
    T.falsy(w:IsShown(), "the quiet work ends")
    T.falsy(bad.dluiUnusable, "done before it's opened")
    -- A skill rising in a fight waits for the opening.
    need.red = true
    ns.Items.ForgetUsable()
    ns.FillAll()
    f:Show(); f:Hide()
    T.truthy(bad.dluiUnusable)
    stub.EnterCombat()
    need.red = false
    skillUp()
    f:Show()
    T.falsy(bad.dluiUnusable, "opened mid-fight: right at once")
    stub.LeaveCombat()
    _G.C_TooltipInfo, _G.C_SkillInfo = nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
