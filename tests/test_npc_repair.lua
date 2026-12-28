local stub = require("stub")

-- Repairing at vendors (Npc/Repair.lua): it lives in the core, so it works with the
-- Bags module off, and a player from before it moved keeps what they had.

local vendor, repaired

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

-- opts.saved: the saved data the player logs in with (none: a new player).
local function login(game, opts)
    opts = opts or {}
    local DUI = stub.Load({ game = game, bags = opts.bags, before = function()
        if opts.saved then _G.DaylightUIDB = copy(opts.saved) end
        vendor = { can = true, cost = 500, ok = true, guildCan = true, guildMoney = -1, money = 10000, guildBank = 10000 }
        _G.CanMerchantRepair = function() return vendor.can end
        _G.GetRepairAllCost = function()
            if repaired == "guild" or repaired == "self" then return 0, false end
            return vendor.cost, vendor.ok
        end
        _G.RepairAllItems = function(guild)
            if guild and vendor.guildBank < vendor.cost then repaired = "guild failed"; return end
            repaired = guild and "guild" or "self"
        end
        _G.CanGuildBankRepair = function() return vendor.guildCan end
        _G.GetGuildBankWithdrawMoney = function() return vendor.guildMoney end
        _G.GetMoney = function() return vendor.money end
    end })
    return DUI
end

local function visit()
    repaired = nil
    stub.FireEvent("MERCHANT_SHOW"); stub.RunTimers()
    local got = repaired
    stub.FireEvent("MERCHANT_CLOSED"); stub.RunTimers()
    return got
end

-- Saved data from a version whose repair switches were the Bags module's.
local function old(bags, chars)
    return { version = 2, oneStandard = true, characters = chars or {},
        profileData = { [DaylightUI.DB.DEFAULT] = { general = {}, positions = {}, modules = { Bags = bags } } } }
end

local function row(key)
    for _, page in ipairs(stub.npc.OPTIONS.pages) do
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items) do if item.key == key or item.label == key then return item, page end end
        end
    end
end

for _, game in ipairs({ "forever", "retail" }) do
    local function test(name, fn) T.test("repair, " .. game .. ": " .. name, fn) end

    test("own money, guild money when allowed, says when short, all without the Bags module", function()
        login(game)
        T.isnil(DaylightUI:GetModule("Bags"), "no Bags here")
        T.eq(visit(), "self", "repairs with your own money")
        T.truthy(stub.ChatContains("Repaired for"), "says what it cost")

        vendor.can = false
        T.eq(visit(), nil, "a vendor that can't repair: nothing")
        vendor.can = true

        DaylightUI:Set("NPC", "repairGuild", true)
        T.eq(visit(), "guild", "guild money when on and allowed")
        vendor.guildMoney = 100
        T.eq(visit(), "self", "guild allowance too small: your own money")
        vendor.guildMoney = -1

        for k in pairs(stub.chat) do stub.chat[k] = nil end
        vendor.guildBank = 100
        T.eq(visit(), "self", "the guild bank itself short: your own money after all")
        T.falsy(stub.ChatContains("(guild)"), "and it doesn't say the guild paid")
        T.truthy(stub.ChatContains("Repaired for"))

        repaired = nil
        stub.FireEvent("MERCHANT_SHOW"); stub.FireEvent("MERCHANT_CLOSED"); stub.RunTimers()
        T.eq(repaired, "guild failed", "walked off before the guild's answer: your own money stays yours")
        vendor.guildBank = 10000

        vendor.money = 10; vendor.guildCan = false
        T.eq(visit(), nil, "can't afford it")
        T.truthy(stub.ChatContains("Not enough money to repair"), "says so")
        vendor.money = 10000

        DaylightUI:Set("NPC", "autoRepair", false)
        T.eq(visit(), nil, "off: nothing")
    end)

    test("with Daylight UI's NPC window off it still repairs, and never in combat", function()
        login(game)
        DaylightUI:Set("NPC", "enabled", false)
        T.eq(visit(), "self")
        local was = _G.InCombatLockdown
        _G.InCombatLockdown = function() return true end
        T.eq(visit(), nil, "in combat: nothing")
        _G.InCombatLockdown = was
    end)

    test("with Bags on it repairs once, and the Bags page has no switches for it left", function()
        login(game, { bags = true })
        T.eq(DaylightUI:GetModule("Bags").enabled, true, "Bags is running")
        local calls, was = 0, _G.RepairAllItems
        _G.RepairAllItems = function(g) calls = calls + 1; was(g) end
        T.eq(visit(), "self")
        T.eq(calls, 1)
        T.isnil(stub.bags.DEFAULTS.autoRepair)
        T.isnil(stub.bags.DEFAULTS.repairGuild)
    end)

    test("a player from before with Bags on keeps what they had picked", function()
        login(game)
        login(game, { bags = true, saved = old({}) })
        T.eq(visit(), "self", "never touched: still repairs")

        login(game, { bags = true, saved = old({ autoRepair = false }) })
        T.eq(DaylightUI:Get("NPC", "autoRepair"), false)
        T.eq(visit(), nil, "switched off: stays off")

        login(game, { bags = true, saved = old({ repairGuild = true }) })
        T.eq(visit(), "guild", "guild money picked: still the guild's")
        T.isnil(DaylightUI.DB.Active().modules.Bags.repairGuild, "the old value is gone")
    end)

    test("a player from before with Bags off isn't repaired for until they switch it on", function()
        login(game)
        login(game, { bags = true, saved = old({ enabled = false, repairGuild = true }) })
        T.eq(visit(), nil, "the Bags setting off")

        -- Bags unticked in the AddOns list, which is per character.
        login(game, { saved = old({}) })
        T.eq(visit(), nil, "the addon off")
        local item = row("Repair automatically")
        T.eq(item.get(), false, "and the switch shows it off")
        T.eq(DaylightUI:Get("NPC", "autoRepair"), true, "the shared profile keeps it on for the others")
        item.set(true)
        T.eq(item.get(), true)
        T.eq(visit(), "self", "switched on: repairs")

        local saved = copy(DaylightUIDB)
        login(game, { saved = saved })
        T.eq(visit(), "self", "and still does after a reload")
    end)

    test("a player with Bags on who turns it off later keeps their repairs", function()
        login(game)
        login(game, { bags = true, saved = old({}) })
        local saved = copy(DaylightUIDB)
        login(game, { saved = saved })
        T.eq(visit(), "self")
    end)

    test("an older shared profile or backup brings its repair choice along", function()
        local DUI = login(game)
        DUI.Profiles.Create("Shared", { general = {}, positions = {}, modules = { Bags = { enabled = true, autoRepair = false, repairGuild = true } } })
        local p = DaylightUIDB.profileData.Shared
        T.eq(p.modules.NPC.autoRepair, false)
        T.eq(p.modules.NPC.repairGuild, true)
        T.isnil(p.modules.Bags.autoRepair)
        DUI.Profiles.Create("Blank", { general = {}, positions = {}, modules = {} })
        T.falsy(DaylightUIDB.profileData.Blank.modules.NPC.autoRepair == false, "a blank one repairs, the default")
        DUI.DB.Init()
        T.falsy(DaylightUIDB.profileData.Blank.modules.NPC.autoRepair == false, "and stays that way at the next login")
    end)

    test("the switches sit on the NPC window's page, guild money only while repairing", function()
        login(game)
        local item, page = row("Repair automatically")
        local guild = row("repairGuild")
        T.truthy(item and guild)
        T.eq(page.id, "window")
        local function get(k) return DaylightUI:Get("NPC", k) end
        T.eq(guild.disabled(get), false)
        item.set(false)
        T.eq(DaylightUI:Get("NPC", "autoRepair"), false)
        T.eq(guild.disabled(get), true)
        T.eq(item.default(), true)
    end)
end
