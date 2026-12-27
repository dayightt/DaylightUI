local stub = require("stub")
local CW = require("charworld")
local CR = require("charworld_retail")

local function load(spec, game)
    local world = (game == "forever" and CW or CR).world(spec)
    local DUI = stub.Load({ character = true, inspect = true, game = game or "retail", before = function() world() end })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    DUI:Set("general", "motion", false)
    DUI:Set("Character", "enabled", true); stub.RunTimers()
    ToggleCharacter("PaperDollFrame"); stub.character.Follow.Tick(); stub.RunTimers()
    return DUI, stub.character
end

local HERO, MYTH = { "Hero", 974, 6, 6 }, { "Myth", 978, 4, 6 }
local function item(name, t) t = t or {}; t.quality, t.level = t.quality or 4, t.level or 321; return CW.item(name, t) end
local function gear(items, more)
    local spec = { class = "PALADIN", specIndex = 2, items = items }
    for k, v in pairs(more or {}) do spec[k] = v end
    return spec
end
local function words(fs) return ((fs:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
-- A letter is a bit over half its size wide, so a smaller size really is narrower.
local function measured(fn)
    stub.measure = function(fs) local _, size = fs:GetFont(); return #words(fs) * (size or 12) * 0.55, (size or 12) * 1.2 end
    local ok, err = pcall(fn)
    stub.measure = nil
    if not ok then error(err, 0) end
end

T.test("retail gear: each slot shows name, track and rank, item level, sockets, enchant", function()
    local _, ns = load(gear({
        Neck = item("Aqirbane Reliquary", { track = MYTH, sockets = { 5, 6 } }),
        Legs = item("Dreamweaver Leggings", { track = HERO, enchantId = 7937, enchant = "+41 Intellect & +4% Mana |A:Professions-ChatIcon-Quality-12-Tier2:20:20|a" }),
        Feet = item("Goldfeather Boots", { track = HERO, enchantId = 7993, enchant = "Enchant Boots - Shaladrassil's Roots |A:Professions-ChatIcon-Quality-12-Tier2:20:20|a" }),
    }))
    local f = ns.Slots.frames
    T.eq(f.Neck.name:GetText(), "Aqirbane Reliquary")
    T.eq(words(f.Neck.line), "Myth 4/6  ·  ilvl 321")
    T.eq(f.Neck.socketsShown, 2)
    T.eq(f.Neck.sockets[1].gem:GetTexture(), "icon:gem5")
    T.eq(f.Legs.enchant:GetText(), "+41 Intellect & +4% Mana", "a kit says its stats, without the quality icon")
    T.eq(f.Feet.enchant:GetText(), "Shaladrassil's Roots", "a scroll only says its name")
    T.truthy(f.Feet.enchant:IsShown())
    clean()
end)

T.test("retail gear: the enchant's words for every choice, in other dashes too", function()
    local _, ns = load(gear({}))
    local E = ns.GearInfo.EnchantText
    T.eq(E("Enchant Ring - Silvermoon's Alacrity", "full"), "Enchant Ring - Silvermoon's Alacrity")
    T.eq(E("Ringverzauberung \226\128\147 Eile", "short"), "Eile")
    T.eq(E("+29 Haste - 2", "short"), "+29 Haste - 2")
    T.eq(E("|cn00FF00FF:Arcane Surge|r", "stats"), "Arcane Surge")
    T.isnil(E("Arcane Surge", "off"))
end)

T.test("retail gear: the right column is mirrored", function()
    local _, ns = load(gear({ Neck = item("A", { track = HERO }), Waist = item("B", { track = HERO, sockets = { 5 } }) }))
    local f = ns.Slots.frames
    T.eq((f.Neck.line:GetPoint(1)), "TOPLEFT")
    T.eq((f.Waist.line:GetPoint(1)), "TOPRIGHT")
    local p, _, edge, x = f.Waist.sockets[1]:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(edge, "LEFT"); T.truthy(x < 0)
end)

T.test("retail gear: a missing enchant glows red, an empty or addable socket amber, both say both", function()
    local _, ns = load(gear({
        Shoulder = item("Mantle", { track = HERO }), Wrist = item("Deflectors", { track = HERO, sockets = { false } }),
        Waist = item("Skullsash", { track = HERO }), Finger1 = item("Band", { track = HERO, sockets = { false } }),
        Trinket0 = item("Seastone", { track = HERO }) }))
    local f = ns.Slots.frames
    T.eq(words(f.Shoulder.alert), "Missing enchant"); T.eq(f.Shoulder.washKind, "enchant")
    T.eq(words(f.Wrist.alert), "Empty socket"); T.eq(f.Wrist.washKind, "socket")
    T.eq(words(f.Waist.alert), "Add socket"); T.eq(f.Waist.washKind, "socket")
    T.eq(words(f.Finger1.alert), "Missing enchant  ·  Empty socket"); T.eq(f.Finger1.washKind, "both")
    T.isnil(f.Trinket0.washKind); T.falsy(f.Trinket0.alert:IsShown())
    T.truthy(f.Shoulder.wash[1]:IsShown()); T.falsy(f.Trinket0.wash[1]:IsShown())
    clean()
end)

T.test("retail gear: a leveling character gets no alerts", function()
    local _, ns = load(gear({ Shoulder = item("Mantle", { track = HERO }), Wrist = item("Cuffs", { track = HERO, sockets = { false } }) }, { leveling = true }))
    T.isnil(ns.Slots.frames.Shoulder.washKind); T.isnil(ns.Slots.frames.Wrist.washKind)
end)

T.test("retail gear: add socket only on helm, wrist and waist of current gear", function()
    local _, ns = load(gear({ Head = item("Old Helm", { enchantId = 1, enchant = "x" }), Waist = item("Crafted Belt", { craftedQuality = 5 }), Feet = item("Boots", { track = HERO, enchantId = 1, enchant = "x" }) }))
    local f = ns.Slots.frames
    T.isnil(f.Head.washKind, "old gear without a track"); T.eq(f.Waist.washKind, "socket"); T.isnil(f.Feet.washKind)
end)

T.test("retail gear: an off hand that isn't a weapon isn't missing an enchant", function()
    local _, ns = load(gear({ SecondaryHand = item("Spine", { track = HERO }) }))
    T.isnil(ns.Slots.frames.SecondaryHand.washKind)
end)

T.test("retail gear: crafted and Venomforged items wear their badge, others none", function()
    local _, ns = load(gear({ Neck = item("Reliquary", { track = MYTH, bonus = { 40, 12856 } }), Wrist = item("Cuffs", { craftedQuality = 5, sockets = { 5 } }),
        Back = item("Shawl", { track = HERO, bonus = { 40 } }) }))
    local f = ns.Slots.frames
    T.truthy(f.Neck.badge:IsShown()); T.truthy(f.Neck.badge.tex:GetTexture():find("ui%-venomforged"))
    T.truthy(f.Wrist.badge.tex:GetTexture():find("ui%-crafted")); T.falsy(f.Back.badge:IsShown())
end)

T.test("retail gear: a Venomforged item with no rank left shows its track alone", function()
    local _, ns = load(gear({ Neck = item("Reliquary", { track = { "Mythos", 978, 0, 0 } }) }))
    T.eq(words(ns.Slots.frames.Neck.line), "Mythos  ·  ilvl 321")
end)

T.test("retail gear: enchanting the item clears its alert at once", function()
    local _, ns = load(gear({ Chest = item("Robes", { track = HERO }) }))
    local h, x = ns.Slots.frames.Chest, CW.state.items[CW.SLOT_IDS.Chest]
    T.eq(h.washKind, "enchant")
    x.enchantId, x.enchant = 7985, "Enchant Chest - Mark of the Rootwarden"
    stub.FireEvent("PLAYER_EQUIPMENT_CHANGED", 5, true); stub.RunTimers()
    T.isnil(h.washKind); T.eq(h.enchant:GetText(), "Mark of the Rootwarden"); T.falsy(h.alertIcon:IsShown())
end)

T.test("retail gear: late item data fills the row, in a fight too", function()
    local _, ns = load(gear({ Neck = item("Reliquary", { track = MYTH, sockets = { 5 }, loading = true }) }))
    local h = ns.Slots.frames.Neck
    T.eq(h.socketsShown, 0)
    stub.inCombat = true
    CW.state.items[CW.SLOT_IDS.Neck].loading = nil
    stub.FireEvent("GET_ITEM_INFO_RECEIVED", 1, true); stub.RunTimers()
    T.eq(h.socketsShown, 1); T.eq(words(h.line), "Myth 4/6  ·  ilvl 321")
    stub.inCombat = false
    clean()
end)

T.test("retail gear: an enchant whose words can't be read yet isn't a missing one", function()
    local _, ns = load(gear({ Chest = item("Robes", { track = HERO, enchantId = 7985 }) }))
    T.isnil(ns.Slots.frames.Chest.washKind)
end)

T.test("retail gear: broken and Repair soon come first, shirts and empty slots stay quiet", function()
    local _, ns = load(gear({ Chest = item("Robes", { track = HERO, cur = 0, max = 100, enchantId = 1, enchant = "x" }), Shirt = item("Yellow Shirt", { quality = 1 }) }))
    local f = ns.Slots.frames
    T.truthy(words(f.Chest.line):find("Broken"))
    T.eq(f.Shirt.line:GetText(), ns.Gear.LABEL.Shirt)
    T.eq(f.Head.line:GetText(), "Empty"); T.isnil(f.Head.washKind); T.falsy(f.Head.badge:IsShown())
    clean()
end)

T.test("retail gear: a long name shrinks to 11, then cuts, and nothing overlaps at Large", function()
    measured(function()
        local DUI, ns = load(gear({ Finger0 = item(string.rep("Lang", 20), { track = { "Abenteurer", 971, 6, 6 }, sockets = { false }, enchantId = 1, enchant = "Verzauberung des Ringes" }),
            Head = item("Enigmatic Dreamweaver's Crown of", { track = HERO, sockets = { 1 }, enchantId = 1, enchant = "x" }) }))
        local h = ns.Slots.frames.Finger0
        T.eq(select(2, h.name:GetFont()), 11)
        T.near(h.name:GetWidth(), 222, 1)
        local _, size = ns.Slots.frames.Head.name:GetFont()
        T.truthy(size < 14 and size > 11, "shrinks only as far as it must: " .. tostring(size))
        DUI:Set("Character", "gear.size", { name = 17, level = 16, enchant = 16, alert = 15 }); stub.RunTimers()
        local last
        for _, fs in ipairs({ h.name, h.line, h.enchant, h.alert }) do
            local _, _, _, _, y = fs:GetPoint(1)
            local _, s = fs:GetFont()
            if last then T.truthy(last - y >= 0, "lines overlap") end
            T.truthy(y <= 33.5 and y - s * 1.12 >= -33.5, "inside its row")
            last = y - s * 1.12
        end
    end)
end)

T.test("retail gear: the retail window lays out to the mock-up's numbers", function()
    local _, ns = load(gear({}))
    local P = ns.CharacterPage
    T.eq(ns.Window.Width(), 1164); T.eq(ns.Window.H, 720)
    local R = P.Rects(1164, 720 - ns.Window.HEADER, true)
    T.deq(R.left, { x = 16, y = -9, w = 292 }); T.deq(R.right, { x = 503, y = -9, w = 292 })
    T.eq(R.stats.w, 337); T.eq(R.stats.x, 811)
    T.eq(R.bottom[1].x, 222); T.eq(R.bottom[2].x, 490); T.eq(R.bottom[1].y, -538)
    T.eq(R.model.w, 262); T.eq(R.model.h, 515); T.eq(P.ROW, 66)
    T.truthy(R.footer.y <= -598, "the footer is under the weapons")
    T.eq(ns.Slots.frames.Head.size, 60)
end)

T.test("retail gear: the game's button covers the 60 px icon", function()
    local _, ns = load(gear({ Head = item("Helm") }))
    for key, h in pairs(ns.Slots.frames) do
        local _, rel = h.button:GetPoint(1)
        T.eq(rel, h.icon, key); T.near(h.icon:GetWidth(), 60, 1, key)
    end
end)

T.test("retail gear: the window fits the screen", function()
    local _, ns = load(gear({}))
    local w, h = UIParent:GetSize()
    UIParent:SetSize(1366, 700)
    T.truthy(ns.Window.H * ns.Window.Scale() <= 700)
    UIParent:SetSize(1000, 768)
    T.truthy(ns.Window.Width() * ns.Window.Scale() <= 1000)
    UIParent:SetSize(w, h)
end)

T.test("retail gear: the inspect window keeps its 48 px icons", function()
    load(gear({}))
    local Slots = stub.character.Slots
    local h = Slots.Make(UIParent, "Head", "left", nil, {})
    T.eq(h.size, 48); T.isnil(h.row)
    Slots.Layout(h, 200, true)
    Slots.Paint(h, stub.character.Gear.Read("Head"), { itemLevel = true })
    clean()
end)

T.test("retail gear: icons only keeps the level, the badge and a warning sign", function()
    local DUI, ns = load(gear({ Shoulder = item("Mantle", { track = HERO, craftedQuality = 5 }) }))
    DUI:Set("Character", "names", false); stub.RunTimers()
    local h = ns.Slots.frames.Shoulder
    T.eq(h.corner:GetText(), "321"); T.truthy(h.badge:IsShown()); T.truthy(h.alertIcon:IsShown())
    T.falsy(h.name:IsShown()); T.falsy(h.alert:IsShown()); T.isnil(h.washKind)
    local p, rel, edge = h.alertIcon:GetPoint(1)
    T.eq(p, "TOPRIGHT"); T.eq(rel, h.icon); T.eq(edge, "TOPRIGHT", "in the icon's corner, not beside it")
    T.truthy(h.alertBack:IsShown())
    DUI:Set("Character", "names", true); stub.RunTimers()
    T.truthy(h.name:IsShown()); T.eq(h.washKind, "enchant"); T.falsy(h.alertBack:IsShown())
    clean()
end)

T.test("retail gear: a set still leaves a slot out by its name", function()
    local _, ns = load(gear({ Head = item("Helm", { track = HERO }) }))
    ns.Slots.LeaveOut({ [1] = true }, function() end)
    T.eq(ns.Slots.frames.Head.line:GetText(), "Left out")
    ns.Slots.LeaveOut(nil)
    T.eq(words(ns.Slots.frames.Head.line), "Hero 6/6  ·  ilvl 321")
end)

local function optionRow(DUI, key)
    local page = DUI.Options.GetPage("Character.window")
    for _, g in ipairs(page.groups) do
        for _, it in ipairs(g.items) do if it.key == key or it.label == key then return it, g, page end end
    end
end

T.test("retail gear: every gear display setting is on the Character page and changes the row", function()
    local DUI, ns = load(gear({ Wrist = item("Cuffs", { track = HERO, sockets = { false }, craftedQuality = 5 }),
        Chest = item("Robes", { track = HERO, enchantId = 1, enchant = "Enchant Chest - Mark", bonus = { 13852 } }),
        Shoulder = item("Mantle", { track = HERO }), Waist = item("Belt", { track = HERO }) }))
    local f = ns.Slots.frames
    local function set(key, v)
        local it, g = optionRow(DUI, "gear." .. key)
        T.truthy(it, key .. " has a row"); T.eq(g.tab or "Gear display", "Gear display")
        DUI:Set("Character", "gear." .. key, v); stub.RunTimers()
    end
    set("names", false); T.eq(f.Wrist.name:GetText(), "")
    set("level", "long"); T.eq(words(f.Wrist.line), "Hero 6/6  ·  Item level 321")
    set("level", "number"); set("track", "rank"); T.eq(words(f.Wrist.line), "6/6  ·  321")
    set("track", "off"); T.eq(words(f.Wrist.line), "321")
    set("enchant", "full"); T.eq(f.Chest.enchant:GetText(), "Enchant Chest - Mark")
    set("enchant", "off"); T.falsy(f.Chest.enchant:IsShown()); T.isnil(f.Chest.washKind, "a hidden enchant isn't missing")
    set("gems", "icon"); T.eq(f.Wrist.sockets[1]:GetWidth(), 16)
    set("gems", "off"); T.eq(f.Wrist.socketsShown, 0); T.eq(f.Wrist.washKind, "socket", "still empty")
    set("warnEmpty", false); T.isnil(f.Wrist.washKind)
    set("warnEnchant", false); T.isnil(f.Shoulder.washKind)
    set("warnSocket", false); T.isnil(f.Waist.washKind)
    set("badgeCrafted", false); T.falsy(f.Wrist.badge:IsShown())
    set("badgeVenom", false); T.falsy(f.Chest.badge:IsShown())
    set("size.level", 12); T.eq(select(2, f.Wrist.line:GetFont()), 12)
    set("size.name", 12); set("size.enchant", 12); set("size.alert", 12); set("fit", false)
    clean()
end)

T.test("retail gear: a preset sets its rows, and changing one says Custom", function()
    local DUI = load(gear({}))
    local it = optionRow(DUI, "Preset")
    T.eq(it.get(), "compact")
    it.set("minimal"); stub.RunTimers()
    T.eq(DUI:Get("Character", "gear.level"), "number"); T.eq(DUI:Get("Character", "gear.names"), false); T.eq(it.get(), "minimal")
    DUI:Set("Character", "gear.track", "off"); T.eq(it.get(), "custom")
    it.set("original"); T.eq(DUI:Get("Character", "gear.warnEnchant"), false)
    local size = optionRow(DUI, "All lines")
    T.eq(size.get(), "balanced"); size.set("large")
    T.eq(DUI:Get("Character", "gear.size.name"), 17); T.eq(size.get(), "large")
end)

T.test("retail gear: nothing of it reaches Forever", function()
    local DUI, ns = load(gear({ Head = item("Helm") }, { class = "WARRIOR" }), "forever")
    T.eq(ns.GearRow, false); T.eq(ns.GearInfo, false)
    T.eq(ns.Window.W, 1000); T.eq(ns.Window.H, 580 + ns.Window.HEADER); T.eq(ns.Slots.frames.Head.size, 48)
    local R = ns.CharacterPage.Rects(1000, 580, true)
    T.deq(R.left, { x = 16, y = -12, w = 200 }); T.eq(R.stats.w, 280); T.deq(R.right, { x = 1000 - 16 - 280 - 8 - 200, y = -12, w = 200 })
    DUI:Set("Character", "gear.level", "number"); stub.RunTimers()
    T.eq(words(ns.Slots.frames.Head.line), "Item level 321")
    local page = DUI.Options.GetPage("Character.window")
    for _, g in ipairs(page.groups) do
        for _, it in ipairs(g.items) do
            if g.tab == "Gear display" or tostring(it.key):find("^gear%.") then T.truthy(it.hidden and it.hidden(function() end), it.label) end
        end
    end
    clean()
end)

-- The Stats tab ------------------------------------------------------------------------

local RAID, KEYS, PVP, WORLD = 3, 1, 2, 6
local function week(more)
    local w = { rating = 1840, tier = { [7] = true }, crests = { [3445] = { "Hero Mistcrest", 12, 45, 90 }, [3446] = { "Myth Mistcrest", 3, 20, 90 } },
        vault = { { RAID, 2, 1 }, { RAID, 4, 1 }, { RAID, 6, 1 }, { KEYS, 1, 5 }, { KEYS, 4, 5 }, { KEYS, 8, 5 }, { WORLD, 2, 8 }, { WORLD, 4, 8 }, { WORLD, 8, 8 } } }
    for k, v in pairs(more or {}) do w[k] = v end
    return w
end
local function column(ns) return ns.window.pages.character.stats end
local function bars(ns)
    local out = {}
    for _, r in ipairs(column(ns).groups.enhancements.rows) do if r:IsShown() then out[#out + 1] = r; out[r.row.id] = r end end
    return out
end

T.test("retail stats tab: the tabs fill the column, slanted between each other", function()
    local _, ns = load(gear({}))
    local S = ns.Sidebar
    local w, right = S.bar:GetWidth(), 0
    T.eq(S.tabs.stats.text:GetText(), "Stats", "the game's \"Character Stats\" is too long for a third of the column")
    T.eq(w, 337)
    for i, id in ipairs(S.PANES) do
        local _, _, _, x = S.tabs[id]:GetPoint(1)
        T.eq(S.tabs[id]:GetHeight(), 38)
        if i > 1 then T.near(x - (right - S.TAB_SLANT), 3, 0.01, "3 between the slants") else T.eq(x, 0) end
        right = x + S.tabs[id]:GetWidth()
    end
    T.near(right, w, 0.01)
    clean()
end)

-- Haste past its first breakpoint, mastery short of it although its percent is higher.
local function past(more)
    local R = CW.state.retail
    R.haste, R.mastery, R.versatility, R.versatilityFlat = 36.4, 47.93, 6.15, 0
    R.bonus, R.ratings = { [9] = 15.97, [18] = 34.6, [26] = 27.2 }, { [9] = 717, [18] = 1840, [26] = 1253, [29] = 98 }
    for k, v in pairs(more or {}) do R[k] = v end
    stub.character.Window.Refresh(); stub.RunTimers()
end
local function small(ns)
    local out = {}
    for _, r in ipairs(column(ns).small) do if r:IsShown() then out[#out + 1] = r; out[r.row.id] = r end end
    return out
end
local function isWarn(fs)
    local r, g, b = fs:GetTextColor()
    local c = stub.addon.Style.INK.WARN
    return math.abs(r - c[1]) + math.abs(g - c[2]) + math.abs(b - c[3]) < 0.01
end

T.test("retail stats tab: four big rows, and only the one past a breakpoint says so", function()
    local DUI, ns = load(gear({}, { specIndex = 3 }))
    stub.addon = DUI
    past()
    local b = bars(ns)
    T.eq(#b, 4)
    T.eq(b[1]:GetHeight(), 42)
    T.eq(b.haste.value:GetText(), "36.4%"); T.eq(b.mastery.value:GetText(), "47.9%")
    T.truthy(isWarn(b.haste.value)); T.falsy(isWarn(b.mastery.value), "only what gear gives counts")
    T.eq(b.haste.worth:GetText(), "worth 90%"); T.eq(b.haste.worth:GetAlpha(), 1); T.eq(b.haste.wash:GetAlpha(), 1)
    T.eq(b.mastery.worth:GetAlpha(), 0); T.eq(b.mastery.wash:GetAlpha(), 0)
    past({ bonus = { [9] = 15.97, [18] = 47, [26] = 29.99 } })
    T.eq(b.haste.worth:GetText(), "worth 70%", "on the third breakpoint")
    T.eq(b.mastery.worth:GetAlpha(), 0)
    past({ bonus = { [9] = 15.97, [18] = 12, [26] = 27 } })
    T.falsy(isWarn(b.haste.value), "gear swapped away: calm again"); T.eq(b.haste.wash:GetAlpha(), 0)
    clean()
end)

T.test("retail stats tab: each stat wears its tooltip color, and amber past a breakpoint still wins", function()
    local DUI, ns = load(gear({}, { specIndex = 3 }))
    stub.addon = DUI
    past({ leech = 3, avoidance = 1, speed = 1, bonus = { [9] = 15.97, [18] = 12, [26] = 27, [17] = 3, [21] = 1, [14] = 1 } })
    local C = DUI.Style.STAT_COLORS
    local function wears(r, c, what)
        local red, g, b = r.value:GetTextColor()
        T.near(red, c[1], 0.01, what); T.near(g, c[2], 0.01, what); T.near(b, c[3], 0.01, what)
    end
    local b, s = bars(ns), small(ns)
    wears(b.crit, C["Critical Strike"], "crit"); wears(b.haste, C.Haste, "haste")
    wears(b.mastery, C.Mastery, "mastery"); wears(b.versatility, C.Versatility, "versatility")
    wears(s.leech, C.Leech, "leech"); wears(s.avoidance, C.Avoidance, "avoidance"); wears(s.speed, C.Speed, "speed")
    CW.state.secret = true
    stub.FireEvent("UNIT_AURA", "player"); stub.RunTimers()
    wears(b.mastery, C.Mastery, "hidden by a fight")
    CW.state.secret = nil
    past()
    T.truthy(isWarn(b.haste.value)); wears(b.mastery, C.Mastery, "the others keep theirs")
    clean()
end)

T.test("retail stats tab: the hover says what each breakpoint is worth and the rating to the next", function()
    local DUI, ns = load(gear({}, { specIndex = 3 }))
    past()
    local text
    local function record(fn)
        local rows, line, double = {}, GameTooltip.AddLine, GameTooltip.AddDoubleLine
        GameTooltip.AddLine = function(_, l) rows[#rows + 1] = tostring(l) end
        GameTooltip.AddDoubleLine = function(_, l, r) rows[#rows + 1] = tostring(l) .. "=" .. tostring(r) end
        fn()
        GameTooltip.AddLine, GameTooltip.AddDoubleLine = line, double
        text = table.concat(rows, " | ")
    end
    local function hover(id)
        local r = bars(ns)[id] or small(ns)[id]
        record(function() r:GetScript("OnEnter")(r) end)
        return r
    end
    hover("haste")
    T.truthy(text:find("34.6%%"), text); T.truthy(text:find("%+257"), text)
    -- Haste and what else speeds you up multiply: 1.39 * 1.364 / 1.346.
    T.truthy(text:find("40.9%%"), text); T.truthy(text:find("80%%"), text)
    hover("mastery")
    T.truthy(text:find("50.7%%"), text)
    -- The game's mastery hover redraws itself while it shows: the lines come back with it.
    local old, oldShow = _G.PaperDollFrame_SetMastery, _G.PaperDollStatTooltip
    _G.PaperDollStatTooltip = function() end
    local function enter(f) f.UpdateTooltip = f.onEnterFunc; GameTooltip:SetText("Mastery"); GameTooltip:Show() end
    _G.PaperDollFrame_SetMastery = function(f) f.onEnterFunc = enter end
    local m = hover("mastery")
    T.truthy(text:find("50.7%%"), text)
    record(function() m:UpdateTooltip() end)
    T.truthy(text:find("50.7%%"), "after a redraw: " .. text)
    _G.PaperDollFrame_SetMastery, _G.PaperDollStatTooltip = old, oldShow
    past({ masteryCoef = 1.5, mastery = 60 })
    hover("mastery")
    T.truthy(text:find("40.8%%"), "from gear, as your spec's mastery counts it: " .. text)
    T.truthy(text:find("64.2%%"), text)
    past({ bonus = { [9] = 15.97, [18] = 0, [26] = 27.2 }, ratings = {}, haste = 3 })
    hover("haste")
    T.falsy(text:find("inf") or text:find("nan"), text)
    CW.state.secret = true
    stub.character.Window.Refresh(); stub.RunTimers()
    hover("haste")
    T.falsy(text:find("Breakpoints"), "a fight hides the numbers: " .. text)
    clean()
end)

T.test("retail stats tab: in a fight the hidden numbers go to the text and amber stays", function()
    local DUI, ns = load(gear({}, { specIndex = 3 }))
    stub.addon = DUI
    past()
    CW.state.secret = true
    stub.FireEvent("UNIT_AURA", "player"); stub.RunTimers()
    local b = bars(ns)
    T.truthy(isWarn(b.haste.value)); T.eq(b.haste.worth:GetText(), "worth 90%"); T.falsy(isWarn(b.mastery.value))
    clean()
end)

T.test("retail stats tab: first opened in a fight it still draws", function()
    local world = CR.world(gear({}, { week = week() }))
    local DUI = stub.Load({ character = true, game = "retail", before = function() world(); CW.state.secret = true end })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    DUI:Set("Character", "enabled", true); stub.RunTimers()
    ToggleCharacter("PaperDollFrame"); stub.character.Follow.Tick(); stub.RunTimers()
    T.truthy(#bars(stub.character) >= 3)
    clean()
end)

T.test("retail stats tab: a tank's small stats take two lines and the week still fits", function()
    local DUI, ns = load(gear({ Neck = item("A", { track = MYTH }) }, { week = week() }))
    stub.addon = DUI
    CW.state.stats.dodge, CW.state.stats.parry, CW.state.stats.block = 9, 8, 20
    C_PaperDollInfo.OffhandHasShield = function() return true end
    past({ leech = 11, avoidance = 2, speed = 1, bonus = { [9] = 10, [17] = 11, [18] = 31, [21] = 2, [14] = 1, [26] = 20 } })
    local b, s, pane = bars(ns), small(ns), column(ns)
    T.eq(#b, 4); T.eq(#s, 6)
    T.truthy(pane.week.crest:IsShown(), "all four week rows")
    T.eq(s.leech.value:GetText(), "11%"); T.truthy(isWarn(s.leech.value), "leech's first breakpoint is 10")
    T.falsy(isWarn(s.block.value), "block has none")
    T.truthy(pane.content:GetHeight() <= pane:GetHeight() - 2 * ns.StatColumn.TOP, pane.content:GetHeight() .. " in " .. pane:GetHeight())
    T.eq(pane.bar.max or 0, 0, "the bar knows it all fits without being told")
    T.eq(pane.bar:GetAlpha(), 0, "it all fits: no scroll bar, content " .. pane.content:GetHeight() .. " view " .. pane.scroll:GetHeight())
    past({ leech = 0, avoidance = 0, speed = 0 })
    T.eq(#small(ns), 3 + (small(ns).speed and 1 or 0), "a stat you have none of leaves")
    clean()
end)

T.test("retail stats tab: the tiles count what the gear misses", function()
    local _, ns = load(gear({
        Shoulder = item("Mantle", { track = HERO }), Finger1 = item("Band", { track = HERO, sockets = { false, false } }),
        Wrist = item("Deflectors", { track = HERO, sockets = { false }, cur = 47, max = 50 }), Neck = item("Chain", { track = HERO, sockets = { 5 } }) }))
    local t = column(ns).tiles
    local bare = 0
    for _, h in pairs(ns.Slots.frames) do if h.washKind == "enchant" or h.washKind == "both" then bare = bare + 1 end end
    T.truthy(bare >= 2)
    T.eq(t.enchant.num:GetText(), tostring(bare), "as many as the slots that glow for it")
    T.eq(t.socket.num:GetText(), "3")
    T.eq(t.durability.num:GetText(), "94%")
    T.falsy(ns.window.pages.character.foot.dura:IsShown(), "the footer doesn't say the durability twice")
    ns.Sidebar.tabs.titles:Click(); stub.RunTimers()
    T.truthy(ns.window.pages.character.foot.dura:IsShown(), "beside another tab it does")
    clean()
end)

local function lit(ns)
    local out = {}
    for i, r in ipairs(ns.Week.Vault().rows) do out[i] = r.done end
    return table.concat(out, " ")
end

T.test("retail week: the vault's three rows, rating, crests and class set", function()
    local _, ns = load(gear({ Head = item("Crown", { track = HERO, set = 7 }), Chest = item("Robe", { track = { "Hero", 974, 2, 6 }, set = 7 }),
        Finger0 = item("Ring A", { set = 9 }), Finger1 = item("Ring B", { set = 9 }), Neck = item("Chain", { set = 9 }) }, { week = week() }))
    T.eq(lit(ns), "0 2 3")
    local W = column(ns).week
    T.eq(words(W.rating.value), "1840")
    T.eq(W.crest.label:GetText(), "Hero Mistcrest")
    T.eq(words(W.crest.value), "45 of 90", "what was earned counts toward the cap, not what is left")
    T.eq(words(W.tier.value), "2 of 4", "matching jewelry is no class set")
    T.truthy(W.vault.pips[1]:IsShown())
    clean()
end)

T.test("retail week: the crest follows the best track with ranks to go", function()
    local _, ns = load(gear({ Neck = item("A", { track = MYTH }), Head = item("B", { track = { "Hero", 974, 2, 6 } }) }, { week = week() }))
    T.eq(column(ns).week.crest.label:GetText(), "Myth Mistcrest")
    CW.state.items[CW.SLOT_IDS.Neck] = item("C", { track = { "Myth", 978, 6, 6 } })
    stub.FireEvent("PLAYER_EQUIPMENT_CHANGED", 2, false); stub.RunTimers()
    T.eq(column(ns).week.crest.label:GetText(), "Hero Mistcrest")
    CW.state.week.crests[3445][3] = 60
    stub.FireEvent("CURRENCY_DISPLAY_UPDATE", 3445); stub.RunTimers()
    T.eq(words(column(ns).week.crest.value), "60 of 90")
    clean()
end)

T.test("retail week: waiting rewards say so, and PvP stands in without a world row", function()
    local _, ns = load(gear({}, { week = week({ vault = { { PVP, 100, 100 }, { PVP, 200, 100 }, { PVP, 300, 100 } } }) }))
    T.eq(lit(ns), "0 0 1")
    CW.state.week.waiting = true
    stub.FireEvent("WEEKLY_REWARDS_UPDATE"); stub.RunTimers()
    local v = column(ns).week.vault
    T.eq(v.value:GetText(), "Rewards waiting"); T.falsy(v.pips[1]:IsShown())
    clean()
end)

T.test("retail week: nothing known yet is a zero, never an error, and no crest row", function()
    local _, ns = load(gear({}))
    local W = column(ns).week
    T.eq(lit(ns), "0 0 0"); T.eq(words(W.rating.value), "0"); T.eq(words(W.tier.value), "0 of 4")
    T.falsy(W.crest:IsShown())
    for _, r in pairs(W) do r:GetScript("OnEnter")(r); r:GetScript("OnLeave")(r) end
    clean()
end)

T.test("retail week: under the level cap there is no week", function()
    local _, ns = load(gear({}, { leveling = true, week = week() }))
    T.falsy(column(ns).weekHead:IsShown()); T.falsy(column(ns).week.vault:IsShown())
    T.truthy(column(ns).tiles.enchant:IsShown())
    clean()
end)

T.test("forever: the stats keep their folding groups", function()
    local _, ns = load({ class = "PALADIN" }, "forever")
    T.falsy(ns.StatColumn); T.falsy(ns.Week); T.falsy(column(ns).column)
    T.truthy(column(ns).groups.attributes.head:IsShown())
    clean()
end)
