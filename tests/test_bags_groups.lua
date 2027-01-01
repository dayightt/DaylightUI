local stub = require("stub")
local BW = require("bagworld")

-- Your own groups and the ones brought over from Baganator, junk selling, the bank
-- and what a layout reads. The rest of the bag window is in test_bags.
local world, setup, login, open = BW.world, BW.setup, BW.login, BW.open
local headerFits, tabsOnTitleRow, categoryWorld, catLogin = BW.headerFits, BW.tabsOnTitleRow, BW.categoryWorld, BW.catLogin
local groupOf, settleFeel, at, sortStep = BW.groupOf, BW.settleFeel, BW.at, BW.sortStep
local filledRight = BW.filledRight

T.test("bags: your own groups, from a search, come first; rename and reorder", function()
    local ns = catLogin()
    local B, Cat = ns.Bags, ns.Categories
    local key = Cat.AddCustom("Shinies", "q>=rare")
    T.eq(groupOf(ns, B.buttons[0][1]), key, "the rare weapon in the custom group")
    T.eq(Cat.Order()[2], key, "after Recent")
    Cat.Rename("armor", "Clothes")
    T.eq(Cat.Get("armor").name, "Clothes")
    local before = Cat.Order()
    local i
    for n, k in ipairs(before) do if k == "armor" then i = n end end
    Cat.Move("armor", -1)
    T.eq(Cat.Order()[i - 1], "armor", "moved up one")
    Cat.DeleteCustom(key)
    T.isnil(Cat.Get(key))
    T.eq(groupOf(ns, B.buttons[0][1]), "weapon")
end)

T.test("bags: a built-in group can be deleted (its items go where they'd go next) and brought back", function()
    local ns = catLogin()
    local B, Cat = ns.Bags, ns.Categories
    T.eq(groupOf(ns, B.buttons[0][1]), "weapon")
    T.truthy(Cat.CanDelete("weapon"))
    T.eq(Cat.CanDelete("other"), false, "Other catches what's left: it stays")
    T.eq(Cat.CanDelete("empty"), false, "and so do the empty slots")
    Cat.Delete("weapon")
    T.isnil(Cat.Get("weapon"), "gone")
    for _, k in ipairs(Cat.Order()) do T.truthy(k ~= "weapon", "out of the order") end
    T.eq(groupOf(ns, B.buttons[0][1]), "other", "the weapon falls to Other")
    Cat.Pin(9, "weapon")
    T.isnil(Cat.PinOf(9), "nothing can be moved into a deleted group")
    T.eq(Cat.Removed()[1], "weapon", "listed to bring back")
    Cat.Restore("weapon")
    T.truthy(Cat.Get("weapon"))
    T.eq(groupOf(ns, B.buttons[0][1]), "weapon", "back where it was")
    -- Sets and quest items come before Junk so they're never sold. Deleting those
    -- groups mustn't make a gray set or quest item junk.
    Cat.Delete("sets"); Cat.Delete("quest")
    T.eq(Cat.TESTS.junk({ quality = 0, inSet = true }), false, "a gray set item is never junk")
    Cat.Restore("sets"); Cat.Restore("quest")
    -- In the options list a built-in line's delete works, but Other's doesn't.
    local list
    for _, page in ipairs(ns.OPTIONS.pages) do
        for _, card in ipairs(page.groups or {}) do
            for _, item in ipairs(card.items) do if item.label == "Groups" then list = item end end
        end
    end
    local row = CreateFrame("Frame")
    list.build(row); list.update(row)
    local armor
    for _, line in ipairs(row.lines) do if line.key == "armor" then armor = line end end
    armor.delete:GetScript("OnClick")(armor.delete)
    armor.delete:GetScript("OnClick")(armor.delete)
    T.isnil(Cat.Get("armor"), "two clicks delete Armor")
    Cat.Restore("armor")
end)

T.test("bags: Add a group asks only its name, and the empty group waits in the bag to be filled", function()
    local ns, f = catLogin()
    local Cat = ns.Categories
    local add
    for _, page in ipairs(ns.OPTIONS.pages) do
        for _, card in ipairs(page.groups or {}) do
            for _, item in ipairs(card.items) do if item.label == "Add a group" then add = item end end
        end
    end
    local row = CreateFrame("Frame")
    add.build(row)
    row.add:GetScript("OnClick")(row.add)
    stub.Reply("Keepers")
    stub.RunTimers()
    local key = Cat.Custom()[1] and Cat.Custom()[1].key
    T.truthy(key, "one box, and the group exists")
    T.eq(Cat.Get(key).name, "Keepers")
    T.isnil(Cat.Get(key).search, "no search: it takes only what you move to it")
    -- With nothing in it yet, no heading clutters the bag until you hold Shift
    -- with an item on the cursor.
    local function headingOf()
        for _, x in ipairs(f.headings) do if x:IsShown() and x.key == key then return x end end
    end
    T.isnil(headingOf(), "an empty group of yours stays out of the bag")
    _G.CursorHasItem = function() return true end
    stub.FireEvent("CURSOR_CHANGED")
    T.isnil(headingOf(), "an item on the cursor alone moves nothing")
    _G.IsShiftKeyDown = function() return true end
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    local h = headingOf()
    T.truthy(h, "Shift with an item held shows it, to drop on")
    T.truthy(string.find(h.count:GetText(), "drag items here", 1, true), "and says what it's for")
    local hr, hg, hb = h.count:GetTextColor()
    local ink = DaylightUI.Style.INK.LABEL
    T.near(hr, ink[1], 0.01); T.near(hg, ink[2], 0.01); T.near(hb, ink[3], 0.01)
    _G.GetCursorInfo = function() return "item", 9 end
    _G.ClearCursor = function() _G.CursorHasItem = nil end
    h:GetScript("OnReceiveDrag")(h)
    _G.GetCursorInfo = nil
    stub.FireEvent("CURSOR_CHANGED")
    _G.IsShiftKeyDown = nil
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
    ns.Relayout()
    T.eq(groupOf(ns, ns.Bags.buttons[1][2]), key, "dropped in")
    T.eq(headingOf().text:GetText(), "KEEPERS", "the hint goes once it holds something")
    T.eq(headingOf().count:GetText(), "1", "and the count takes its place")
    -- A search can be set and taken away again.
    Cat.SetSearch(key, "q>=rare")
    T.eq(Cat.Get(key).search, "q>=rare")
    Cat.SetSearch(key, "")
    T.isnil(Cat.Get(key).search)
    T.eq(groupOf(ns, ns.Bags.buttons[1][2]), key, "what you moved stays")
    Cat.DeleteCustom(key)
end)

T.test("bags: any item marked as junk sells with the rest; the menu in any view, and a key for the item under the mouse", function()
    local ns = catLogin()
    local Cat, B = ns.Categories, ns.Bags
    local bread = B.buttons[0][8]
    local function sold(id)
        for _, j in ipairs(ns.Junk.Items()) do if string.find(j.link or "", "item:" .. id .. "|", 1, true) then return true end end
        return false
    end
    local grayIn = #ns.Junk.Items() > 0
    T.truthy(Cat.ToggleJunk(8, "Bread"))
    T.eq(Cat.PinOf(8), "junk")
    ns.Relayout()
    T.eq(groupOf(ns, bread), "junk")
    if grayIn then T.truthy(sold(8), "sold at a vendor like a gray") end
    -- Its tooltip carries the junk coin and says it sells.
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    GameTooltip:Show()
    local added, addLine = {}, GameTooltip.AddLine
    GameTooltip.AddLine = function(_, text) added[#added + 1] = text end
    ns.Junk.OnTip(GameTooltip, { id = 8 })
    ns.Junk.OnTip(GameTooltip, { id = 9 })
    GameTooltip.AddLine = addLine
    T.eq(#added, 1, "one line added, only for the marked item")
    T.truthy(ns.Junk.TipText(8):find("bags-junkcoin", 1, true), "the game's junk coin")
    T.truthy(ns.Junk.TipText(8):find("next vendor", 1, true), "says it sells while selling is on")
    DaylightUI:Set("Bags", "sellJunk", false)
    T.falsy(ns.Junk.TipText(8):find("vendor", 1, true), "just Junk with selling off")
    DaylightUI:Set("Bags", "sellJunk", true)
    T.isnil(ns.Junk.TipText(9), "an item not marked: nothing")
    GameTooltip:Hide()
    -- The Alt-right-click menu has the row in bag-by-bag view too.
    ns.module.db.view = "grid"
    local keys, pick
    local openMenu = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, k, _, _, onPick) keys, pick = k, onPick end
    Cat.Menu(bread)
    DaylightUI.Widgets.OpenMenu = openMenu
    local has = false
    for _, k in ipairs(keys) do has = has or k == "junkmark" end
    T.truthy(has, "Sell as junk / Not junk in the menu")
    pick("junkmark")
    T.isnil(Cat.PinOf(8), "Not junk: back to its own group")
    -- The key binding acts on the item under the mouse.
    _G.GetMouseFoci = function() return { bread } end
    T.truthy(BINDING_NAME_DAYLIGHTUI_BAGS_JUNK)
    T.eq(BINDING_HEADER_DAYLIGHTUI, "Daylight UI", "in the Daylight UI key bindings")
    DaylightUI.BagsMarkJunk()
    T.eq(Cat.PinOf(8), "junk")
    _G.GetMouseFoci = function() return { UIParent } end
    DaylightUI.BagsMarkJunk()
    T.eq(Cat.PinOf(8), "junk", "not over a bag item: nothing")
    _G.GetMouseFoci = nil
    -- A locked item marked as junk is unlocked, since you asked for it to go.
    Cat.ToggleLock(9)
    Cat.ToggleJunk(9, "Apple")
    T.falsy(Cat.IsLocked(9))
end)

T.test("bags: your own groups shared as text and imported back", function()
    local ns = catLogin()
    local Cat = ns.Categories
    -- A stand-in for the game's encoder (as in test_profiles): a store behind a token.
    local store = {}
    _G.C_EncodingUtil = {
        SerializeCBOR = function(v) store[#store + 1] = v; return "cbor" .. #store end,
        DeserializeCBOR = function(s) local v = store[tonumber(string.match(s, "^cbor(%d+)$") or "")]
            if not v then error("bad cbor") end; return v end,
        CompressString = function(s) return s end, DecompressString = function(s) return s end,
        EncodeBase64 = function(s) return s end, DecodeBase64 = function(s) return s end,
    }
    T.isnil(Cat.Export(), "nothing of your own to share yet")
    local shiny = Cat.AddCustom("Shinies", "q>=rare")
    local keep = Cat.AddCustom("Keepers")
    Cat.Pin(6948, keep)
    local text = Cat.Export()
    T.eq(string.sub(text, 1, #Cat.SHARE_PREFIX), Cat.SHARE_PREFIX)
    -- Another character gets only Keepers, with another search.
    Cat.DeleteCustom(shiny)
    Cat.SetSearch(keep, "potion")
    Cat.Unpin(6948)
    local list, said = Cat.ReadShared(text)
    T.eq(#list, 2, said)
    T.eq(Cat.ImportShared(list), 2)
    local names = {}
    for _, g in ipairs(Cat.Custom()) do names[g.name] = g end
    T.eq(#Cat.Custom(), 2, "Keepers updated, Shinies added")
    T.eq(names.Shinies.search, "q>=rare")
    T.eq(names.Keepers.search, "potion", "a group shared without a search keeps the one it had")
    T.eq(Cat.PinOf(6948), keep, "the moved item back in Keepers")
    T.isnil(Cat.ReadShared("hello"), "not ours")
    T.isnil(Cat.ReadShared(""), "nothing pasted")
    _G.C_EncodingUtil = nil
end)

-- A small JSON reader standing in for the game's C_EncodingUtil.DeserializeJSON
-- (it errors on bad text, as the game's does).
local function readJSON(s)
    local i = 1
    local function ws() i = string.find(s, "%S", i) or #s + 1 end
    local value
    local function str()
        local out = {}
        i = i + 1
        while true do
            local c = string.sub(s, i, i)
            if c == "" then error("unfinished string") end
            if c == '"' then i = i + 1; return table.concat(out) end
            if c == "\\" then
                i = i + 1
                c = string.sub(s, i, i)
                if c == "n" then c = "\n" end
            end
            out[#out + 1] = c
            i = i + 1
        end
    end
    function value()
        ws()
        local c = string.sub(s, i, i)
        if c == "{" then
            local t = {}
            i = i + 1; ws()
            if string.sub(s, i, i) == "}" then i = i + 1; return t end
            while true do
                ws()
                if string.sub(s, i, i) ~= '"' then error("key expected") end
                local k = str(); ws()
                if string.sub(s, i, i) ~= ":" then error("colon expected") end
                i = i + 1
                t[k] = value(); ws()
                c = string.sub(s, i, i); i = i + 1
                if c == "}" then return t end
                if c ~= "," then error("comma expected") end
            end
        elseif c == "[" then
            local t = {}
            i = i + 1; ws()
            if string.sub(s, i, i) == "]" then i = i + 1; return t end
            while true do
                t[#t + 1] = value(); ws()
                c = string.sub(s, i, i); i = i + 1
                if c == "]" then return t end
                if c ~= "," then error("comma expected") end
            end
        elseif c == '"' then
            return str()
        end
        local num = string.match(s, "^-?%d+%.?%d*", i)
        if num then i = i + #num; return tonumber(num) end
        if string.sub(s, i, i + 3) == "true" then i = i + 4; return true end
        if string.sub(s, i, i + 4) == "false" then i = i + 5; return false end
        if string.sub(s, i, i + 3) == "null" then i = i + 4; return nil end
        error("bad JSON at " .. i)
    end
    local v = value(); ws()
    if i <= #s then error("trailing text") end
    return v
end

-- An export as Baganator's category options write it (one line, keys in any
-- order, as its JSON encoder gives them).
local BAGANATOR = '{"hidden":["default_toy"],"version":1,"order":["default_hearthstone","_Gear","My Gear","Shinies",'
    .. '"__end","----","default_junk","Toys and Pets","default_other","default_special_empty"],'
    .. '"categories":[{"name":"Shinies","priority":250,"search":"#epic|#rare&~#junk"},'
    .. '{"name":"My Gear","search":"#gear&>40&#boe","priority":350},'
    .. '{"search":"#toy|#socket|#locked","priority":50,"name":"Toys and Pets"},'
    .. '{"search":"","priority":50,"name":"Keepers"}],'
    .. '"modifications":[{"source":"Keepers","items":[6948,2589]},{"items":[4306],"source":"default_junk"},'
    .. '{"source":"default_gem","items":[818]},{"source":"Toys and Pets","pets":[1234],"group":"expansion"}]}'

T.test("bags: Baganator's categories come over as your own groups", function()
    local ns = catLogin()
    local Cat = ns.Categories
    _G.C_EncodingUtil = { DeserializeJSON = readJSON }
    local list, said = Cat.ReadShared(BAGANATOR)
    T.truthy(list, said)
    -- Highest priority first, since the first group here that matches wins.
    local names = {}
    for _, g in ipairs(list) do if g.name then names[#names + 1] = g.name end end
    T.eq(table.concat(names, ","), "My Gear,Shinies,Toys and Pets,Keepers")
    local notes = table.concat(list.notes, "; ")
    T.truthy(notes:find("Toys and Pets (left out: #toy, #socket, #locked)", 1, true), notes)
    T.truthy(notes:find("items moved to Gem", 1, true), "the category by a name, not Baganator's key: " .. notes)
    T.truthy(notes:find("battle pets", 1, true), notes)
    T.truthy(notes:find("grouping", 1, true), notes)
    T.truthy(notes:find("sections and dividers", 1, true), notes)
    T.truthy(notes:find("hidden categories", 1, true), notes)

    local mine = Cat.AddCustom("Shinies", "q=1")
    local n, moved = Cat.ImportShared(list)
    T.eq(n, 4, "four groups; the Junk pins aren't a group")
    T.eq(moved.junk, 1)
    local lines = table.concat(Cat.ImportLines(n, moved, list.notes), "\n")
    T.truthy(lines:find("Imported 4 bag groups.", 1, true), lines)
    T.truthy(lines:find("1 item marked as junk. It'll be sold at the next vendor.", 1, true), "said, since a vendor sells them: " .. lines)
    T.truthy(lines:find("Not brought over from Baganator: ", 1, true), lines)
    local by = {}
    for _, g in ipairs(Cat.Custom()) do by[g.name] = g end
    T.eq(#Cat.Custom(), 4, "Shinies updated, not doubled")
    T.eq(by.Shinies.key, mine)
    T.eq(by.Shinies.search, "#epic | #rare & !#junk")
    T.eq(by["My Gear"].search, "#gear & ilvl>40 & #boe")
    T.isnil(by["Toys and Pets"].search, "nothing of its search has a match here")
    T.isnil(by.Keepers.search)
    T.eq(Cat.PinOf(6948), by.Keepers.key, "its moved items pinned")
    T.eq(Cat.PinOf(2589), by.Keepers.key)
    T.eq(Cat.PinOf(4306), "junk", "moved to Baganator's Junk: the Junk group here")
    T.isnil(Cat.PinOf(818))
    -- The translated search works.
    local m = ns.Search.Parse(by["My Gear"].search)
    T.truthy(m({ classID = 4, itemLevel = 50, bindType = 2 }))
    T.falsy(m({ classID = 4, itemLevel = 30, bindType = 2 }))
    _G.C_EncodingUtil = nil
end)

-- Newer Baganator exports pack the table: "BGR!1!", CBOR, compressed, Base64.
local function baganatorCodec()
    local store = {}
    _G.C_EncodingUtil = {
        SerializeCBOR = function(v) store[#store + 1] = v; return "cbor" .. #store end,
        DeserializeCBOR = function(s) local v = store[tonumber(string.match(s, "^cbor(%d+)$") or "")]
            if not v then error("bad cbor") end; return v end,
        CompressString = function(s) return s end, DecompressString = function(s) return s end,
        EncodeBase64 = function(s) return s end, DecodeBase64 = function(s) return s end,
    }
    return function(t) return "BGR!1!" .. _G.C_EncodingUtil.SerializeCBOR(t) end
end

T.test("bags: Baganator's packed BGR!1! export comes over too", function()
    local ns = catLogin()
    local Cat = ns.Categories
    local pack = baganatorCodec()
    -- As its third export version writes it: priority with the modifications.
    local text = pack({ version = 3, addon = "Baganator", kind = "categories",
        categories = { { name = "Low", search = "#potion", source = "a" }, { name = "High", search = "#food", source = "b" } },
        modifications = { { source = "a", priority = 0 }, { source = "b", priority = 3, items = { 6948 } },
                          { source = "default_junk", items = { 4306 }, hideIn = {} } },
        hidden = {}, order = {} })
    -- The paste box wraps long text with line breaks.
    local list, said = Cat.ReadShared(string.sub(text, 1, 4) .. "\n" .. string.sub(text, 5))
    T.truthy(list, said)
    T.eq(list[1].name, "High", "the higher priority first")
    T.eq(list[2].name, "Low")
    T.eq(list[1].items[1], 6948)
    local n, moved = Cat.ImportShared(list)
    T.eq(n, 2)
    T.eq(moved.junk, 1)
    T.isnil(Cat.ReadShared("BGR!1!cbor999"), "damaged")
    _G.C_EncodingUtil = nil
end)

T.test("bags: a whole Baganator profile export brings its categories", function()
    local ns = catLogin()
    local Cat = ns.Categories
    local pack = baganatorCodec()
    local text = pack({ version = 3, addon = "Baganator", kind = "profile",
        custom_categories = { ["1"] = { name = "Ore", search = "ore" } },
        category_modifications = { ["1"] = { addedItems = { ["i:2770"] = true, ["p:12"] = true } },
                                   default_junk = { addedItems = { ["i:4306"] = true } } },
        category_hidden = { default_toy = true }, category_display_order = { "1", "default_junk" } })
    local list, said = Cat.ReadShared(text)
    T.truthy(list, said)
    T.eq(list[1].name, "Ore")
    T.eq(list[1].search, "ore")
    T.eq(list[1].items[1], 2770)
    local notes = table.concat(list.notes, "; ")
    T.truthy(notes:find("battle pets", 1, true), notes)
    T.truthy(notes:find("hidden categories", 1, true), notes)
    _G.C_EncodingUtil = nil
end)

T.test("bags: Syndicator searches turned into the bag search", function()
    local S = catLogin().Search
    stub.SlotNames()
    local function as(text) return (S.FromSyndicator(text)) end
    T.eq(as("#potion|#food"), "#potion | #food")
    T.eq(as("~#junk&#trade goods"), "!#junk & #tradegoods")
    T.eq(as("200-300"), "ilvl200-300")
    T.eq(as("<=10"), "ilvl<=10")
    T.eq(as("123"), "ilvl=123")
    T.eq(as("(#armor|#weapon)"), "#armor | #weapon", "brackets around all of it")
    T.eq(as("hearthstone"), "hearthstone", "a name stays a name")
    -- Brackets inside are multiplied out.
    local s, dropped = S.FromSyndicator("#armor&(#cloth|#leather)")
    T.eq(s, "#armor & #cloth | #armor & #leather")
    T.eq(#dropped, 0)
    T.eq(as("!gear&(#cloth|#tailoring|#first aid)"), "!gear & #cloth | !gear & #tailoring | !gear & #first aid")
    s, dropped = S.FromSyndicator("#armor&((#cloth|#leather)&#boe)")
    T.isnil(s, "brackets in brackets aren't followed")
    T.eq(#dropped, 1)
    -- The game's own names for types and slots, "&" taken out as Baganator does.
    T.eq(as("#herb|#alchemy"), "#herb | #alchemy")
    T.eq(as("#metal stone|#parts"), "#metal stone | #parts")
    T.eq(as("#tabard|#shirt"), "#tabard | #shirt")
    T.eq(as("#open"), "#open")
    T.eq(as("#crafting reagent|#reagent"), "#reagent", "the same word twice comes once")
    -- Leaving out one term of an & would let in more than it should: the whole
    -- & part goes. Leaving out one side of | only lets in less.
    s, dropped = S.FromSyndicator("#gear&#boa")
    T.isnil(s, "not every piece of gear")
    T.eq(dropped[1], "#gear & #boa")
    s, dropped = S.FromSyndicator("#potion|#boa")
    T.eq(s, "#potion")
    T.eq(dropped[1], "#boa")
    T.isnil(as("#locked"), "a keyword only Daylight UI has isn't one of Baganator's")
    T.isnil(as("locked"))
    T.isnil(as(""))
end)

-- A player's whole Baganator setup left out its mounts, pets, ore and fish
-- groups and its reputation turn-ins.
T.test("bags: Baganator's short words, mounts, pets and long lists come over", function()
    local S = catLogin().Search
    stub.SlotNames()
    local function as(text) return (S.FromSyndicator(text)) end
    -- Baganator matches a keyword by its start: #metal is Metal & Stone, #fish
    -- is Fishing and Fishing Poles.
    T.eq(as("#reagent & (#ore | #metal | #parts)"), "#reagent & #metal stone | #reagent & #parts")
    local s, dropped = S.FromSyndicator("#reagent & (#cooking | #fish | meat)")
    T.eq(s, "#reagent & #cooking | #reagent & #fishing | #reagent & #fishing poles | #reagent & meat")
    T.eq(dropped[1], nil, "nothing left out")
    T.eq(as("#mount"), "#mount")
    T.eq(as("#battle pet"), "#companion pets")
    T.eq(as("#pet"), "#companion pets")
    -- Two bracketed lists multiplied out run long, and still come over.
    local words = {}
    for i = 1, 48 do words[i] = "word" .. i end
    s, dropped = S.FromSyndicator("(#miscellaneous | #reagent) & (" .. table.concat(words, " | ") .. ")")
    T.truthy(s, table.concat(dropped, "; "))
    local n = select(2, string.gsub(s, "|", "|")) + 1
    T.eq(n, 96)
    -- The words still find the items.
    local mount = { classID = 15, subClassID = 5 }
    T.truthy(S.GameWord("mount")(mount))
    T.truthy(S.GameWord("companion pets")({ classID = 15, subClassID = 2 }))
end)

T.test("bags: the game's own type and slot names are search words", function()
    local S = catLogin().Search
    stub.SlotNames()
    local function hit(text, facts) return S.Parse(text)(facts) == true end
    T.truthy(hit("#herb", { classID = 7, subClassID = 9 }))
    T.falsy(hit("#herb", { classID = 7, subClassID = 7 }))
    T.truthy(hit("#metal stone", { classID = 7, subClassID = 7 }), "Metal & Stone without its &")
    T.truthy(hit("#trinket", { classID = 4, subClassID = 0, equipLoc = "INVTYPE_TRINKET" }))
    T.truthy(hit("#shields", { classID = 4, subClassID = 6, equipLoc = "INVTYPE_SHIELD" }))
    T.truthy(hit("#leather", { classID = 4, subClassID = 2 }), "leather armor")
    T.truthy(hit("#leather", { classID = 7, subClassID = 6 }), "and leather to craft with")
    T.truthy(hit("#cloth", { classID = 4, subClassID = 1, equipLoc = "INVTYPE_CHEST" }))
    T.falsy(hit("#cloth", { classID = 4, subClassID = 1, equipLoc = "INVTYPE_CLOAK" }), "every cloak is cloth")
    T.truthy(hit("#fishing", { classID = 9, subClassID = 9 }))
    T.truthy(hit("#open", { openable = true }))
    T.falsy(hit("#open", { openable = false }))
    T.truthy(hit("#weapon", { classID = 2 }), "Daylight UI's own keyword still answers")
    T.falsy(hit("#nothing like it", { classID = 7, subClassID = 9 }))
end)

T.test("bags: a slot or type name is found without its spaces and hyphens", function()
    local S = catLogin().Search
    stub.SlotNames()
    -- Letters of more than one byte stay whole: "\195\160" (a with a grave accent)
    -- ends in the byte that is a space in older encodings.
    _G.INVTYPE_2HWEAPON = "\195\160 deux mains"
    _G.INVTYPE_WEAPON = "한손 장비"
    local function hit(text, facts) return S.Parse(text, true)(facts) == true end
    local main = { name = "Cruel Barb", classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPONMAINHAND" }
    local off = { name = "Dirk", classID = 2, subClassID = 15, equipLoc = "INVTYPE_WEAPONOFFHAND" }
    local held = { name = "Tome", classID = 4, subClassID = 0, equipLoc = "INVTYPE_HOLDABLE" }
    for _, word in ipairs({ "mainhand", "main-hand", "#mainhand", "MainHand" }) do
        T.truthy(hit(word, main), word)
        T.falsy(hit(word, off), word .. " leaves the off hand")
        T.falsy(hit(word, held), word .. " leaves held items")
    end
    for _, word in ipairs({ "offhand", "off-hand", "#offhand" }) do
        T.truthy(hit(word, off), word .. ": weapons")
        T.truthy(hit(word, held), word .. ": held items")
        T.falsy(hit(word, main), word .. " leaves the main hand")
    end
    T.falsy(hit("!offhand", held), "and with a not")
    T.truthy(hit("heldinoffhand", held))
    T.truthy(hit("firstaid", { classID = 9, subClassID = 7 }), "a recipe kind")
    T.truthy(hit("\195\160deuxmains", { equipLoc = "INVTYPE_2HWEAPON" }), "French")
    T.falsy(hit("\195deuxmains", { equipLoc = "INVTYPE_2HWEAPON" }), "no letter loses a byte")
    T.truthy(hit("한손장비", { equipLoc = "INVTYPE_WEAPON" }), "Korean")
    -- Words that worked before find what they did.
    T.truthy(hit("main hand", main))
    T.truthy(hit("off hand", off))
    T.falsy(hit("off hand", held), "the slot's full name is that slot alone")
    T.truthy(hit("held in off-hand", held))
    T.falsy(hit("held in off-hand", off))
    T.truthy(hit("offhand", { name = "Offhand Training Dummy" }), "names still match")
    T.falsy(hit("#cloth-", { classID = 4, subClassID = 1, equipLoc = "INVTYPE_CHEST" }), "a one-word name needs no short form")
    T.truthy(hit("tradegoods", { classID = 7 }))
    -- A saved group's search reads the word as it always did, so nothing moves.
    T.falsy(S.Parse("offhand")(held))
    T.falsy(S.Parse("mainhand")(main))
    -- A Baganator import still goes by the exact names, as Baganator does.
    T.isnil((S.FromSyndicator("#offhand")))
end)

T.test("bags: a Baganator export with spaces survives the paste box", function()
    local ns = catLogin()
    local Cat = ns.Categories
    _G.C_EncodingUtil = { DeserializeJSON = readJSON }
    local shown = DaylightUI.Profiles.Wrap(BAGANATOR)
    T.falsy(shown:find("Toys and Pets", 1, true), "the box took the spaces out")
    local list = Cat.ReadShared(Cat.Unwrapped(shown, BAGANATOR))
    T.eq(list[3].name, "Toys and Pets")
    T.eq(Cat.Unwrapped("other", BAGANATOR), "other", "text changed since: what's shown")
    _G.C_EncodingUtil = nil
end)

T.test("bags: text that isn't a bag groups string is refused politely", function()
    local ns = catLogin()
    local Cat = ns.Categories
    _G.C_EncodingUtil = { DeserializeJSON = readJSON }
    local list, why = Cat.ReadShared("{not json")
    T.isnil(list)
    T.eq(why, "that isn't a Daylight UI or Baganator bag groups string")
    T.isnil(Cat.ReadShared('{"version":9,"layout":[1,2]}'), "a different export of Baganator's")
    list, why = Cat.ReadShared('{"version":9,"categories":[{"priority":1}]}')
    T.isnil(list, "no category with a name")
    T.eq(why, "it has no groups in it")
    -- A newer export with fields this doesn't know still brings its categories.
    list = Cat.ReadShared('{"version":3,"categories":[{"name":"Ore","search":"ore","color":"ff0000","sections":[1]}]}')
    T.eq(list[1].search, "ore")
    _G.C_EncodingUtil = nil
    list, why = Cat.ReadShared('{"categories":[]}')
    T.isnil(list, "a client without the reader")
    T.eq(why, "this game client can't read bag groups")
end)

T.test("bags: Baganator moves to built-in categories: game names, deleted groups and long names", function()
    local ns = catLogin()
    local Cat = ns.Categories
    _G.C_EncodingUtil = { DeserializeJSON = readJSON }
    local long = string.rep("Long name ", 7)
    Cat.Delete("weapon")
    local had = C_Item.GetItemClassInfo
    C_Item.GetItemClassInfo = function(id) return id == 3 and "Gem" or nil end
    local list = Cat.ReadShared('{"categories":[{"name":"' .. long .. '","search":""}],"modifications":['
        .. '{"source":"' .. long .. '","items":[25]},{"source":"default_weapon","items":[2589]},'
        .. '{"source":"default_gem","items":[818]},{"source":"default_auto_inventory_slots","items":[17]},'
        .. '{"source":"default_hearthstone","items":[6948]}]}')
    C_Item.GetItemClassInfo = had
    local notes = table.concat(list.notes, "; ")
    T.truthy(notes:find("items moved to Gem, Gear by slot", 1, true), "the game's own word, else a plain one: " .. notes)
    T.truthy(notes:find("items moved to Weapons, a group you deleted", 1, true), notes)
    local n, moved = Cat.ImportShared(list)
    T.eq(n, 1)
    T.eq(Cat.PinOf(25), Cat.Custom()[1].key, "a name over 60 letters still finds its items")
    T.isnil(Cat.PinOf(2589), "never pinned to a deleted group")
    T.eq(moved.hearthstone, 1)
    -- Only moves to built-in groups: nothing reads "Imported 0".
    n, moved = Cat.ImportShared(Cat.ReadShared('{"categories":[],"modifications":[{"source":"default_hearthstone","items":[6948]}]}'))
    local lines = table.concat(Cat.ImportLines(n, moved, {}), "\n")
    T.falsy(lines:find("Imported 0", 1, true), lines)
    T.truthy(lines:find("1 item moved to Hearthstone.", 1, true), lines)
    _G.C_EncodingUtil = nil
end)

T.test("bags: Import groups in the options takes a Baganator export, spaces and all", function()
    local ns = catLogin()
    local Cat = ns.Categories
    _G.C_EncodingUtil = { DeserializeJSON = readJSON }
    local printed = {}
    local print0 = DaylightUI.Print
    DaylightUI.Print = function(msg) printed[#printed + 1] = msg end
    local share
    for _, page in ipairs(ns.OPTIONS.pages) do
        for _, card in ipairs(page.groups or {}) do
            for _, item in ipairs(card.items) do if item.label == "Share your groups" then share = item end end
        end
    end
    local row = CreateFrame("Frame")
    share.build(row)
    row.inn:GetScript("OnClick")(row.inn)
    local box = _G.DaylightUIProfileBox
    local changed = box.edit:GetScript("OnTextChanged")
    -- A paste: the box puts the long text in lines, taking its spaces out.
    box.edit.__text = BAGANATOR
    changed(box.edit, true)
    T.falsy(box.edit:GetText():find("Toys and Pets", 1, true), "wrapped in the box")
    local status = box.status.__text
    T.truthy(status:find("Toys and Pets", 1, true), status)
    T.truthy(status:find("Some Baganator rules have no match here.", 1, true), status)
    -- Typing in the wrapped text can't bring the spaces back: say so.
    box.edit.__text = string.gsub(box.edit:GetText(), "Keepers", "Keeper")
    changed(box.edit, true)
    T.truthy(box.status.__text:find("paste it again", 1, true), box.status.__text)
    -- Pasted again whole, it imports with its spaces.
    box.edit.__text = BAGANATOR
    changed(box.edit, true)
    box.go:GetScript("OnClick")()
    local names = {}
    for _, g in ipairs(Cat.Custom()) do names[g.name] = true end
    T.truthy(names["Toys and Pets"], "its spaces kept")
    local said = table.concat(printed, "\n")
    T.truthy(said:find("Imported 4 bag groups.", 1, true), said)
    T.truthy(said:find("marked as junk", 1, true), said)
    T.truthy(said:find("Not brought over from Baganator:", 1, true), said)
    DaylightUI.Print = print0
    _G.C_EncodingUtil = nil
end)

T.test("bags: an empty group of yours can wait only in the bag, never in the bank or a saved copy", function()
    local ns = catLogin()
    local key = ns.Categories.AddCustom("Keepers")
    local function has(window)
        for _, g in ipairs(ns.Layout.Groups(ns.module.db, window)) do
            if g.key == key then return true end
        end
        return false
    end
    T.eq(has(ns.window), false, "hidden while empty")
    ns.module.db.emptyGroups = true
    T.eq(has(ns.window), true, "Show empty groups keeps it in the bag")
    local other = { set = ns.window.set, held = {} }
    T.eq(has(other), false)
    ns.module.db.emptyGroups = nil
    ns.Categories.DeleteCustom(key)
end)

T.test("W.Prompt: a box asked from an accepted one stays open", function()
    catLogin()
    local W = DaylightUI.Widgets
    local got
    W.Prompt("First", "", function(v)
        got = v
        W.Prompt("Second", "", function() end)
    end)
    stub.Reply(" Keepers ")
    T.eq(got, "Keepers", "trimmed, inside the click")
    T.truthy(stub.AskText() == "Second" and _G.DaylightUIAsk:IsShown(), "the second box is up")
    stub.Dismiss()
end)

T.test("bags: recent items first, for a while", function()
    local ns = catLogin()
    local Cat = ns.Categories
    _G.C_NewItems = { IsNewItem = function(bag, slot) return bag == 0 and slot == 5 end }
    local now, getTime = stub.now, _G.GetTime
    stub.now = 1000
    _G.GetTime = function() return stub.now end
    ns.Relayout()
    T.eq(groupOf(ns, ns.Bags.buttons[0][5]), "recent")
    _G.C_NewItems.IsNewItem = function() return false end
    stub.now = 1000 + 16 * 60
    ns.Relayout()
    T.eq(groupOf(ns, ns.Bags.buttons[0][5]), "armor", "after the timeout, its own group")
    _G.C_NewItems = nil
    stub.now, _G.GetTime = now, getTime
end)

T.test("bags: with the option on, a new item shows in Recent and in its own group", function()
    local ns = catLogin()
    _G.C_NewItems = { IsNewItem = function(bag, slot) return bag == 0 and slot == 5 end }
    local item = ns.Bags.buttons[0][5]
    ns.Relayout()
    local function copies()
        local where = {}
        for _, g in ipairs(ns.Layout.Groups(ns.module.db, ns.window)) do
            for _, e in ipairs(g.entries) do
                if e.button == item or e.twinOf == item then where[#where + 1] = g.key end
            end
        end
        return table.concat(where, ",")
    end
    T.eq(copies(), "recent", "off by default: only in Recent")
    DaylightUI:Set("Bags", "recentInGroup", true)
    ns.Relayout()
    T.eq(copies(), "recent,armor", "on: in Recent and in Armor")
    local twin = ns.Bags.Twin(0, 5)
    T.truthy(twin:IsShown(), "the copy is placed")
    T.eq(twin:GetParent():GetID(), 0, "the copy is the same bag")
    T.eq(twin:GetID(), 5, "and the same slot")
    _G.C_NewItems.IsNewItem = function() return false end
    ns.Categories.ClearRecent()
    ns.Relayout()
    T.eq(copies(), "armor", "no longer new: once, in its group")
    T.falsy(twin:IsShown(), "the copy goes")
    DaylightUI:Set("Bags", "recentInGroup", false)
    _G.C_NewItems = nil
end)

T.test("bags: an item marked as junk wears the junk coin like a gray one", function()
    local ns = catLogin()
    local Cat, B = ns.Categories, ns.Bags
    local bread = B.buttons[0][8]
    T.falsy(ns.Keep.AnyMarkedJunk(ns.window), "nothing marked yet")
    Cat.ToggleJunk(8, "Bread")
    ns.Relayout()
    ns.Items.Fill(bread)
    T.eq(bread.calls.UpdateJunkItem[1], 0, "the game's coin is asked for as on a gray item")
    T.truthy(ns.Keep.AnyMarkedJunk(ns.window))
    Cat.ToggleJunk(8, "Bread")
end)

T.test("bags: right-clicking the Recent heading clears it", function()
    local ns = catLogin()
    local cleared = 0
    _G.C_NewItems = { IsNewItem = function(bag, slot) return cleared == 0 and bag == 0 and slot == 5 end,
                      ClearAll = function() cleared = cleared + 1 end }
    ns.Relayout()
    T.eq(groupOf(ns, ns.Bags.buttons[0][5]), "recent")
    local head
    for _, h in ipairs(ns.window.headings) do if h.key == "recent" and h:IsShown() then head = h end end
    T.truthy(head, "the Recent heading")
    local picked, keys
    local openMenu = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, k, _, _, onPick) keys, picked = k, onPick end
    head:GetScript("OnClick")(head, "RightButton")
    DaylightUI.Widgets.OpenMenu = openMenu
    T.falsy(ns.Categories.IsCollapsed("recent"), "a right-click doesn't fold it")
    T.eq(keys and keys[1], "clear")
    picked("clear")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(cleared, 1, "the game's new flags cleared too")
    T.eq(groupOf(ns, ns.Bags.buttons[0][5]), "armor", "back in its own group")
    _G.C_NewItems = nil
end)

T.test("bags: Recent can be turned off from its heading and back on", function()
    local ns = catLogin()
    local Cat = ns.Categories
    _G.C_NewItems = { IsNewItem = function(bag, slot) return bag == 0 and slot == 5 end }
    ns.Relayout()
    T.eq(groupOf(ns, ns.Bags.buttons[0][5]), "recent")
    local head
    for _, h in ipairs(ns.window.headings) do if h.key == "recent" and h:IsShown() then head = h end end
    local picked, keys
    local openMenu = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, k, _, _, onPick) keys, picked = k, onPick end
    head:GetScript("OnClick")(head, "RightButton")
    DaylightUI.Widgets.OpenMenu = openMenu
    T.eq(keys and keys[2], "off")
    picked("off")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(Cat.RecentShown(), "off")
    T.eq(groupOf(ns, ns.Bags.buttons[0][5]), "armor", "a new item goes straight to its own group")
    Cat.SetRecentShown(true)
    stub.RunTimers()
    T.truthy(Cat.RecentShown())
    T.eq(groupOf(ns, ns.Bags.buttons[0][5]), "recent", "back on, new items gather again")
    _G.C_NewItems = nil
end)

-- A blank slot in Recent. The slot filled empty, then the item came, and another
-- bag's change laid it out as Recent while only refilling that other bag.
T.test("bags: an item a layout finds in a bag that didn't change gets its icon", function()
    local ns = catLogin()
    open(ns)
    local slot = ns.Bags.buttons[1][3]
    T.isnil(slot.calls.SetItemButtonTexture[1], "empty to start")
    _G.C_NewItems = { IsNewItem = function(bag, s) return bag == 1 and s == 3 end }
    world.items[1][3] = { iconFileID = 777, stackCount = 1, quality = 1, hyperlink = "|Hitem:77|h", itemID = 77 }
    stub.FireEvent("BAG_UPDATE", 0)
    stub.FireEvent("BAG_UPDATE_DELAYED")
    stub.RunTimers()
    T.eq(groupOf(ns, slot), "recent")
    T.eq(slot.calls.SetItemButtonTexture[1], 777, "its icon, without a hover")
    T.eq(slot.icon:GetAlpha(), 1)
    _G.C_NewItems = nil
end)

T.test("bags: an item the game hasn't given an icon yet gets it once it loads", function()
    local ns = login()
    local loaded = {}
    _G.Item = { CreateFromBagAndSlot = function(_, bag, slot)
        return { IsItemEmpty = function() return false end,
                 ContinueOnItemLoad = function(_, fn) loaded[bag .. ":" .. slot] = fn end }
    end }
    open(ns)
    local slot = ns.Bags.buttons[0][3]
    world.items[0][3] = { stackCount = 1, quality = 1, hyperlink = "|Hitem:2318|h", itemID = 2318 }
    stub.FireEvent("BAG_UPDATE", 0)
    stub.FireEvent("BAG_UPDATE_DELAYED")
    stub.RunTimers()
    T.truthy(loaded["0:3"], "asked to be told when it loads")
    world.items[0][3].iconFileID = 2318
    loaded["0:3"]()
    T.eq(slot.calls.SetItemButtonTexture[1], 2318, "its icon, without a hover")
    T.eq(slot.icon:GetAlpha(), 1)
    _G.Item = nil
end)

T.test("bags: opening a vendor sells the Junk group, one at a time, and says what it came to", function()
    local ns = catLogin()
    local Cat = ns.Categories
    local sold = {}
    C_Container.UseContainerItem = function(bag, slot) sold[#sold + 1] = bag .. ":" .. slot end
    local getInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(link)
        local r = { getInfo(link) }
        if link == "|Hitem:2|h" or link == "|Hitem:9|h" then
            return "name", link, 0, 1, 1, "", "", 20, "", 1, 25, 0, 0, 0
        end
        return unpack(r)
    end
    Cat.Pin(9, "junk")                       -- apples you marked as junk
    world.items[0][7] = { iconFileID = 107, stackCount = 1, quality = 0, hyperlink = "|Hitem:10|h", itemID = 10, hasNoValue = true }
    stub.FireEvent("MERCHANT_SHOW")
    for _ = 1, 5 do stub.RunTimers() end
    T.eq(table.concat(sold, ","), "0:2,1:2", "the gray item and your own junk; nothing without a price")
    T.truthy(stub.ChatContains("Sold 2 junk items for"), "one line in chat")
    sold = {}
    DaylightUI:Set("Bags", "sellJunk", false)
    stub.FireEvent("MERCHANT_SHOW")
    stub.RunTimers()
    T.eq(#sold, 0, "off: nothing sold")
end)

T.test("bags: junk selling never sells a gray item in an equipment set or a gray quest item", function()
    local ns = catLogin()
    local sold = {}
    C_Container.UseContainerItem = function(bag, slot) sold[#sold + 1] = bag .. ":" .. slot end
    local getInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(link)
        if link == "|Hitem:2|h" or link == "|Hitem:11|h" then
            return "name", link, 0, 1, 1, "", "", 1, "", 1, 25, 0, 0, 0
        end
        return getInfo(link)
    end
    C_Container.GetContainerItemEquipmentSetInfo = function(bag, slot) return bag == 0 and slot == 2 end
    world.class[11] = 12                    -- a gray quest item
    world.items[0][7] = { iconFileID = 107, stackCount = 1, quality = 0, hyperlink = "|Hitem:11|h", itemID = 11 }
    ns.Relayout()
    T.eq(groupOf(ns, ns.Bags.buttons[0][2]), "sets", "a gray weapon in a set shows with the sets")
    T.eq(groupOf(ns, ns.Bags.buttons[0][7]), "quest", "a gray quest item shows with the quest items")
    stub.FireEvent("MERCHANT_SHOW")
    for _ = 1, 5 do stub.RunTimers() end
    T.eq(#sold, 0, "neither is sold")
    C_Container.GetContainerItemEquipmentSetInfo = nil
end)

-- ---------------------------------------------------------------------
-- The bank
-- ---------------------------------------------------------------------

local function bankWorld()
    local bank = { calls = {}, tabs = { [0] = { { ID = 6 }, { ID = 7 } }, [2] = { { ID = 12 } } },
                   view = { [0] = true, [2] = true }, gold = 5000 }
    _G.Enum.BankType = { Character = 0, Account = 2 }
    _G.Enum.BagIndex = { Characterbanktab = -8, CharacterBankTab_1 = 6 }
    world.sizes[6], world.sizes[7], world.sizes[12] = 8, 4, 10
    world.items[6] = { [1] = { iconFileID = 601, stackCount = 3, quality = 2, hyperlink = "|Hitem:61|h", itemID = 61 } }
    world.items[12] = { [2] = { iconFileID = 1201, stackCount = 1, quality = 4, hyperlink = "|Hitem:121|h", itemID = 121 } }
    _G.C_Bank = {
        CanViewBank = function(t) return bank.view[t] == true end,
        FetchPurchasedBankTabData = function(t) return bank.tabs[t] end,
        FetchNumPurchasedBankTabs = function(t) return #bank.tabs[t] end,
        FetchMaxNumBankTabs = function() return 6 end,
        CloseBankFrame = function() bank.calls.close = (bank.calls.close or 0) + 1 end,
        CanPurchaseBankTab = function(t) return t == 0 end,
        FetchNextPurchasableBankTabData = function() return { tabCost = bank.cost or 10000 } end,
        -- Restricted (HasRestrictions in BankDocumentation). Only the game's own
        -- code may buy, or a secure click (clickSecure's env).
        PurchaseBankTab = function() error("ADDON_ACTION_FORBIDDEN: C_Bank.PurchaseBankTab") end,
        DoesBankTypeSupportMoneyTransfer = function(t) return t == 2 end,
        FetchDepositedMoney = function() return bank.gold end,
        CanDepositMoney = function() return true end,
        CanWithdrawMoney = function() return true end,
        AutoDepositItemsIntoBank = function(t) bank.calls.deposit = t end,
        DoesBankTypeSupportAutoDeposit = function(t) return t == 0 end,
    }
    -- The game's purchase button (BankPanelPurchaseTabButtonMixin:OnClick in
    -- BankFrameTemplates.lua). Its own code shows the CONFIRM_BUY_BANK_TAB pop-up
    -- for the overrideBankType attribute.
    stub.TEMPLATES.BankPanelPurchaseButtonScriptTemplate = function(btn)
        btn:SetScript("OnClick", function(self)
            bank.calls.gamePopup = self:GetAttribute("overrideBankType")
        end)
    end
    C_Container.SortBank = function(t) bank.calls.sort = t end
    -- The game's bank frame (BankFrame.xml, BankFrameTemplates.lua). Its BankPanel
    -- starts hidden, and a right-click in your bags deposits into
    -- BankFrame:GetActiveBankType(), which is nil while that panel is hidden.
    local frame = CreateFrame("Frame", "BankFrame", UIParent)
    local panel = CreateFrame("Frame", nil, frame)
    panel:Hide()
    frame.BankPanel = panel
    -- Only addon code calls SetBankType in this world (the game's own tabs never
    -- run here), so the field it writes is tainted.
    function panel:SetBankType(t) self.bankType = t; stub.Mark(self, "bankType", "DaylightUI") end
    function panel:GetActiveBankType() return self.bankType end
    function frame:GetActiveBankType()
        return self.BankPanel:IsShown() and self.BankPanel:GetActiveBankType() or nil
    end
    -- Forever's own OnShow (BankFrameMixin in Camelot/BankFrame.lua): the first tab
    -- costs 0, and SetTab's PurchaseFirstSlot buys it, as the game's code does. A
    -- frame under a hidden parent gets no OnShow, so it never gets that.
    frame:SetScript("OnShow", function(self)
        panel:Show()
        panel.bankType = 0
        if #bank.tabs[0] == 0 and bank.cost == 0 then
            bank.tabs[0] = { { ID = 6 } }
            bank.cost = 10000
            bank.calls.gameBought = (bank.calls.gameBought or 0) + 1
        end
    end)
    frame:SetScript("OnHide", function() panel:Hide() end)
    frame:Hide()
    return bank
end

-- The game's way in and out of a banker (BankFrame_Open: ShowUIPanel).
local function gameOpensBank()
    BankFrame:Show()
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
end

local function gameClosesBank()
    BankFrame:Hide()
    stub.FireEvent("BANKFRAME_CLOSED")
    stub.RunTimers()
end

-- A right-click on a bag slot, the game's way (ContainerFrame.lua):
-- C_Container.UseContainerItem(bag, slot, nil, BankFrame:GetActiveBankType()).
-- A bank type written by addon code taints the call and the game blocks it. In
-- game this showed as "the game blocked UNKNOWN()" when drinking after a bank visit.
local function rightClickSlot()
    local panel = BankFrame.BankPanel
    local bankType = BankFrame:GetActiveBankType()
    if panel:IsShown() and not issecurevariable(panel, "bankType") then
        error("ADDON_ACTION_BLOCKED: UseContainerItem")
    end
    return bankType
end

local function bankLogin(newCharacter)
    local bank
    local ns
    stub.Load({ bags = true, before = function()
        setup()
        bank = bankWorld()
        if newCharacter then bank.tabs[0], bank.cost = {}, 0 end
    end })
    stub.RunTimers()
    DaylightUI:Set("Bags", "view", "grid")
    DaylightUI:Set("Bags", "bank.view", "grid")
    stub.RunTimers()
    ns = stub.bags
    return ns, bank
end

T.test("bank: portrait header, sub line stops at the tabs, tabs on the title row", function()
    local ns = bankLogin()
    local f = ns.bank
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    headerFits(f, f.bankTabs)
    tabsOnTitleRow(f, f.bankTabs)
    T.truthy(f.sub:GetText():find(" of ", 1, true), "free slots in the sub line")
end)

-- Same pieces as the bags: chips, free bar, plain-money footer, no Sell junk.
local function sameLook(f, what)
    T.truthy(f.portrait:IsShown(), what .. ": portrait shows")
    T.truthy(f.sub:GetText() ~= nil, what .. ": sub line")
    T.truthy(#f.chips > 1, what .. ": chip row")
    T.truthy(f.freeBar:IsShown(), what .. ": free bar")
    T.eq(f.sellJunk, nil, what .. ": no Sell junk")
end

T.test("bank: same header, chips and footer as the bags", function()
    local ns = bankLogin()
    local f = ns.bank
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    sameLook(f, "bank")
    T.truthy(f.sub:GetText():find("of 12 free", 1, true), "N of M free")
    headerFits(f, f.bankTabs)
    tabsOnTitleRow(f, f.bankTabs)
    for _, view in ipairs({ "grid", "categories" }) do
        DaylightUI:Set("Bags", "bank.view", view)
        stub.RunTimers()
        ns.Window.Relayout(f)
        ns.Window.PickChip(f, f.chips[2].id)
        ns.Window.Relayout(f)
        ns.Window.PickChip(f, nil)
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(f.buyTab:IsShown(), "a tab to buy")
    local _, _, _, _, by = f.buyTab:GetPoint(1)
    local _, _, _, _, my = f.money:GetPoint(1)
    T.truthy(by > my, "Buy tab sits on the bar's row, above the money")
    T.truthy(f.freeBar:GetWidth() > 0)
end)

T.test("bank: gold in the account bank is drawn in coins like the bags", function()
    local ns, bank = bankLogin()
    bank.gold = 123456
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    local f = ns.bank
    local account
    for _, t in ipairs(f.bankTabs) do if t.bankType == 2 then account = t end end
    account:GetScript("OnClick")(account)
    stub.RunTimers()
    T.truthy(f.deposit:IsShown(), "the account bank's gold buttons show")
    T.eq(f.money:GetText(), DaylightUI.Widgets.Money(123456), "the account bank's gold in our coins")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bank: before its first tab, the window still builds", function()
    local ns = bankLogin(true)
    local f = ns.bank
    T.eq(ns.Bank.HasTab(), false)
    ns.Window.Relayout(f)
    f:Show()
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(f.sub:GetText() or "", "", "no \"0 of 0 free\" before a tab")
    sameLook(f, "bank, no tab")
    local sub = (f.sub:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.truthy(sub == "" or sub:find("0 of 0 free", 1, true), "sub empty or 0 of 0: " .. sub)
end)

T.test("bank: opens with the bank, the character tabs' slots in our look; the game's bank out of sight", function()
    local ns, bank = bankLogin()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local f = ns.bank
    T.eq(BankFrame:GetParent() ~= UIParent, true, "the game's bank window hidden")
    T.falsy(f:IsShown())
    local calls = world.openAll
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    T.truthy(f:IsShown(), "ours opens with the bank")
    T.noerror(rightClickSlot, "a right-click in your bags at the bank isn't blocked")
    T.truthy(ns.window:IsShown(), "your bags open with it, as the game's bank frame does")
    T.eq(world.openAll, calls, "without the game's OpenAllBags: called from addon code it runs tainted")
    T.eq(world.opener, nil, "the game's who-opened-them local stays untouched")
    local set = ns.Bank.set
    T.eq(set.holders[6]:GetID(), 6, "a holder per tab: the tab's container")
    T.eq(#set.buttons[6], 8); T.eq(#set.buttons[7], 4)
    T.falsy(set.buttons[12], "not the account bank's yet")
    T.eq(set.buttons[6][1].calls.SetItemButtonTexture[1], 601, "filled the game's way")
    T.eq(f.free:GetText(), "11 / 12")
    T.truthy(f.buyTab:IsShown(), "a tab to buy")
    T.falsy(f.deposit:IsShown(), "no gold in the character bank")
    stub.FireEvent("BANKFRAME_CLOSED")
    stub.FinishFade(f)
    T.falsy(f:IsShown(), "and closes with it")
    stub.RunTimers()
    stub.FinishFade(ns.window)
    T.falsy(ns.window:IsShown(), "your bags close with it too")
    T.falsy(IsAnyBagOpen())
    T.eq(world.closeAll, 0, "never through the game's CloseAllBags")
    T.noerror(rightClickSlot, "nor after the bank (a drink, a potion)")
end)

T.test("bank: a new character's first visit gets the game's free first tab, and its slots", function()
    local ns, bank = bankLogin(true)
    local f = ns.bank
    gameOpensBank()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(bank.calls.gameBought, 1, "the game's own bank code bought the free tab")
    T.eq(#ns.Bank.set.buttons[6], 8, "and the bank has slots to drop items in")
    T.eq(f.free:GetText(), "7 / 8")
    T.falsy(BankFrame:GetParent() == UIParent, "the game's bank window stays out of sight")
    T.eq(BankFrame:GetParent(), DaylightUI.Win.Followers.aside, "held aside for its first show")
    T.isnil(stub.ClipAncestor(BankFrame), "never under a clipping frame")
    gameClosesBank()
    stub.FinishFade(f)
    -- From now on it's parked. The game's panel stays hidden, so right-clicks
    -- follow the bank you're looking at.
    gameOpensBank()
    T.falsy(BankFrame.BankPanel:IsVisible(), "the game's panel never shows again")
    T.eq(bank.calls.gameBought, 1, "and nothing else is bought")
    T.noerror(rightClickSlot)
end)

T.test("bank: a character who has a tab keeps the game's bank frame parked: it never runs or buys", function()
    local ns, bank = bankLogin()
    gameOpensBank()
    T.falsy(BankFrame.BankPanel:IsVisible())
    T.falsy(bank.calls.gameBought)
    T.truthy(ns.bank:IsShown())
end)

T.test("bank: a character whose tab shows only once at the banker isn't held aside again next login", function()
    local ns, bank = bankLogin()
    DaylightUI.DB.Character().inventory = { bank = { { size = 8, items = {} } } }
    bank.tabs[0] = {}
    ns.Bank.Park()
    T.truthy(ns.Bank.HasTab(), "the saved copy says this character has one")
    T.falsy(BankFrame:IsVisible())
    gameOpensBank()
    T.falsy(BankFrame.BankPanel:IsVisible())
end)

T.test("bank: the Account tab, with its gold in and out; switching never touches the game's bank type", function()
    local ns, bank = bankLogin()
    local f = ns.bank
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    local account
    for _, t in ipairs(f.bankTabs) do if t.bankType == 2 then account = t end end
    account:GetScript("OnClick")(account)
    T.noerror(rightClickSlot, "picking a tab never taints the game's bank type")
    local set = ns.Bank.set
    T.eq(#set.buttons[12], 10, "the account tab's slots")
    T.falsy(set.buttons[6][1]:IsShown(), "the character tabs' out of sight")
    T.truthy(f.deposit:IsShown()); T.truthy(f.withdraw:IsShown())
    T.eq(f.money:GetText(), "money:5000", "the account bank's gold")
    T.falsy(f.buyTab:IsShown())
    bank.view[2] = false
    account:GetScript("OnClick")(account)
    T.eq(ns.Bank.bankType, 2)
    -- Opening again shows the tab you looked at last.
    bank.view[2] = true
    account:GetScript("OnClick")(account)
    stub.FireEvent("BANKFRAME_CLOSED")
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    T.eq(ns.Bank.bankType, 2, "the account tab again")
    T.noerror(rightClickSlot, "and a right-click still works")
end)

T.test("bank: its own settings, search, sort and deposit; closing ours closes the bank", function()
    local ns, bank = bankLogin()
    local f = ns.bank
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    DaylightUI:Set("Bags", "bank.columns", 4)
    stub.RunTimers()
    local _, _, _, x5, y5 = ns.Bank.set.buttons[6][5]:GetPoint(1)
    T.eq(x5, 0, "four across in the bank")
    T.eq(DaylightUI:Get("Bags", "columns"), 10, "the bag keeps its own")
    f.search:SetText("rare")
    f.search:GetScript("OnTextChanged")(f.search, true)
    T.eq(ns.Bank.set.buttons[6][1].calls.SetMatchesSearch[1], false, "the bank's search dims the bank")
    T.isnil(ns.window.match, "not the bag")
    f.sort:GetScript("OnClick")(f.sort)
    T.eq(bank.calls.sort, 0, "sorts the bank being looked at")
    f.depositButton:GetScript("OnClick")(f.depositButton)
    T.eq(bank.calls.deposit, 0, "reagents into it")
    f.close:GetScript("OnClick")(f.close)
    T.eq(bank.calls.close, 1, "our X closes the game's bank")
end)

-- In game: a bank bag's right-click did nothing, so the bank's Clean Up couldn't
-- be told to leave a bank bag alone. It gets the bag strip's menu now, with the
-- game's own switches: Forever keeps a bank bag's in its tab's settings
-- (depositFlags, written by C_Bank.UpdateBankTabSettings, read by SortBank).
T.test("bank: a bank bag's right-click sets what it holds and whether the bank's Clean Up skips it", function()
    local ns, bank = bankLogin()
    _G.Enum.BagSlotFlags = { DisableAutoSort = 1, ClassEquipment = 2, ClassConsumables = 4, ClassProfessionGoods = 8,
        ClassJunk = 16, ClassQuestItems = 32, ExcludeJunkSell = 64, ClassReagents = 128 }
    local tab = bank.tabs[0][2]
    tab.name, tab.icon, tab.depositFlags = "Spare", 134400, 4   -- holds Consumables
    local updates = {}
    C_Bank.UpdateBankTabSettings = function(t, id, name, icon, flags)
        updates[#updates + 1] = { t, id, name, icon, flags }
        for _, it in ipairs(bank.tabs[t]) do if it.ID == id then it.depositFlags = flags end end
    end
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    ns.bank.Set("showSlots", true); stub.RunTimers()
    ns.Bank.RefreshStrip()
    local menu = {}
    local openMenu = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(owner, keys, values, current, onPick, width, opts)
        menu.owner, menu.keys, menu.values, menu.pick, menu.opts = owner, keys, values, onPick, opts
    end
    local b = ns.Bank.strip.slots[1]   -- the second tab: the first bank bag (container 7)
    T.truthy(b.bought, "a bought slot")
    b:GetScript("OnClick")(b, "RightButton")
    T.eq(menu.owner, b, "a menu opens on the bank bag")
    T.deq(menu.keys, { "holds", "ClassEquipment", "ClassConsumables", "ClassProfessionGoods", "ClassJunk",
        "ClassQuestItems", "ClassReagents", "skips", "clean" }, "what it holds, then Clean Up; no Sell junk at the bank")
    T.truthy(menu.opts.checked("ClassConsumables"), "read from the tab's settings")
    T.falsy(menu.opts.checked("clean"))
    menu.pick("clean")
    T.deq(updates[1], { 0, 7, "Spare", 134400, 5 }, "the tab's own settings, its name and icon kept")
    T.truthy(menu.opts.checked("clean"), "ticked at once")
    T.truthy(ns.Keep.Skipped(7), "the bank's Clean Up skips it")
    menu.pick("ClassConsumables")
    T.eq(updates[2][5], 1, "holds nothing now, still skipped")
    T.falsy(menu.opts.checked("ClassConsumables"))
    -- Its tooltip says so, without the bags' backpack and Sell junk lines.
    local lines = {}
    local tip = GameTooltip
    _G.GameTooltip = { Hide = function() end, SetOwner = function() end, Show = function() end,
        SetBagItem = function() end, NumLines = function() return #lines end,
        SetText = function(_, t) lines[#lines + 1] = t end,
        AddLine = function(_, t) lines[#lines + 1] = t end, AddDoubleLine = function(_, t) lines[#lines + 1] = t end,
        GetOwner = function() end, IsShown = function() return false end }
    C_Container.GetBackpackAutosortDisabled = function() return true end   -- the bags would say so
    b:GetScript("OnEnter")(b)
    b:GetScript("OnLeave")(b)
    _G.GameTooltip = tip
    local said = table.concat(lines, " / ")
    T.truthy(said:find("Clean Up skips this bag.", 1, true), said)
    T.falsy(said:find("backpack", 1, true), said)
    -- A slot not bought yet has nothing to set.
    menu.owner = nil
    local last = ns.Bank.strip.slots[#ns.Bank.strip.slots]
    T.falsy(last.bought)
    last:GetScript("OnClick")(last, "RightButton")
    T.isnil(menu.owner, "no menu on an empty slot")
    -- A tab without settings: the bag's own flag, as for the player's bags.
    tab.depositFlags = nil
    local flags = {}
    C_Container.GetBagSlotFlag = function(bag, flag) return flags[bag .. ":" .. flag] == true end
    C_Container.SetBagSlotFlag = function(bag, flag, on) flags[bag .. ":" .. flag] = on end
    stub.RunTimers()
    b:GetScript("OnClick")(b, "RightButton")
    T.falsy(menu.opts.checked("clean"), "read from the bag")
    menu.pick("clean")
    T.truthy(flags["7:1"], "set on the bag")
    T.eq(#updates, 2, "not the tab's settings")
    DaylightUI.Widgets.OpenMenu = openMenu
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bank: sorting the bank glides the bank, the open bag stays put", function()
    local ns, bank = bankLogin()
    local Feel = DaylightUI.Win.Feel
    world.items[6][3] = { iconFileID = 603, stackCount = 1, quality = 1, hyperlink = "|Hitem:63|h", itemID = 63 }
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    local f, bag = ns.bank, ns.window
    T.truthy(f:IsShown() and bag:IsShown(), "the bank opens the bags too")
    ns.Relayout()
    settleFeel()
    local one, three = ns.Bank.set.buttons[6][1], ns.Bank.set.buttons[6][3]
    local x1, y1 = at(one)
    local x3, y3 = at(three)
    f.sort:GetScript("OnClick")(f.sort)
    T.eq(bank.calls.sort, 0, "the game sorts the bank")
    T.truthy(f.sorting, "the bank holds")
    T.isnil(bag.sorting, "the bag doesn't")
    sortStep(1, 3, 6)
    stub.RunTimers()
    T.falsy(Feel.Moving(three), "nothing moves while it's sorting")
    stub.Advance(ns.Window.SORT_SETTLE)
    stub.RunTimers()
    T.isnil(f.sorting, "settled")
    T.truthy(Feel.Moving(one) and Feel.Moving(three), "both bank slots glide")
    T.eq(select(4, three:GetPoint(1)), x1, "the item that moved starts where it was")
    T.eq(select(5, three:GetPoint(1)), y1)
    T.eq(select(4, one:GetPoint(1)), x3)
    T.eq(select(5, one:GetPoint(1)), y3)
    T.truthy(filledRight(f), "the bank shows what's there")
    for _, s in ipairs(bag.set.Slots()) do T.falsy(Feel.Moving(s.button), "the bag stays put") end
    settleFeel()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bank: Same look as your bags: the shared settings follow the bags, columns stay its own", function()
    local ns = bankLogin()
    local f = ns.bank
    DaylightUI:Set("Bags", "iconSize", 30)
    DaylightUI:Set("Bags", "bank.iconSize", 44)
    stub.RunTimers()
    T.eq(f.Setting("iconSize"), 30, "the bags' slot size")
    T.eq(f.Setting("columns"), 14, "its own columns")
    T.eq(f.Cfg().iconSize, 30, "the layout reads the same")
    f.Set("view", "categories")
    T.eq(DaylightUI:Get("Bags", "view"), "categories", "its view button switches the bags' too")
    DaylightUI:Set("Bags", "bank.ownLook", true)
    T.eq(f.Setting("iconSize"), 44, "its own look: its own size")
    T.eq(f.Cfg().iconSize, 44)
end)

T.test("bank: the upgrade keeps a bank that looked unlike the bags on its own look, once", function()
    local ns = bankLogin()
    local p = { modules = { Bags = { iconSize = 30, bank = { iconSize = 30, columns = 18 } } } }
    ns.UpgradeBank(p)
    T.isnil(p.modules.Bags.bank.ownLook, "it looked the same: follows the bags")
    T.eq(p.modules.Bags.bankLook1, true)
    p = { modules = { Bags = { bank = { spacing = 12 } } } }
    ns.UpgradeBank(p)
    T.eq(p.modules.Bags.bank.ownLook, true, "a different spacing: keeps its own")
    p = { modules = { Bags = { bankLook1 = true, bank = { spacing = 12 } } } }
    ns.UpgradeBank(p)
    T.isnil(p.modules.Bags.bank.ownLook, "only once")
end)

T.test("bank: the categories view, empty slots and all", function()
    local ns = bankLogin()
    DaylightUI:Set("Bags", "bank.view", "categories")
    stub.RunTimers()
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    DaylightUI:Set("Bags", "view", "categories")
    stub.RunTimers()
    local heads = 0
    for _, h in ipairs(ns.bank.headings or {}) do if h:IsShown() then heads = heads + 1 end end
    T.truthy(heads > 0, "the bank's Shelf is packed like the bags'")
    local groups = ns.Layout.Groups(ns.module.db.bank, ns.bank)
    local keys = {}
    for _, g in ipairs(groups) do keys[#keys + 1] = g.key end
    T.truthy(table.concat(keys, ","):find("empty", 1, true), "the bank's empty slots in Empty")
    local empty
    for _, g in ipairs(groups) do if g.key == "empty" then empty = g end end
    T.eq(#empty.entries, 11, "every empty bank slot")
    DaylightUI:Set("Bags", "bank.emptySlots", "grouped")
    stub.RunTimers()
    groups = ns.Layout.Groups(ns.module.db.bank, ns.bank)
    for _, g in ipairs(groups) do if g.key == "empty" then empty = g end end
    T.eq(#empty.entries, 1, "or one tile"); T.eq(empty.entries[1].free, 11)
end)

T.test("bank: categories view open, one stack of a combined pile taken out: the rest still shows", function()
    local function spot(btn)
        local _, _, _, x, y = btn:GetPoint(1)
        return x, y
    end
    local ns = bankLogin()
    categoryWorld()
    world.maxStack[70] = 20
    for slot, n in pairs({ [2] = 20, [3] = 20, [4] = 20, [5] = 4 }) do
        world.items[6][slot] = { iconFileID = 700, stackCount = n, quality = 1, hyperlink = "|Hitem:70|h", itemID = 70, itemName = "Clam" }
    end
    DaylightUI:Set("Bags", "view", "categories")
    stub.RunTimers()
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    local set = ns.Bank.set
    local shown
    for slot = 2, 5 do
        local b = set.buttons[6][slot]
        if b:IsShown() then T.falsy(shown, "one tile for the pile"); shown = b end
    end
    T.truthy(shown, "the pile shows")
    T.eq(shown.calls.count, 64, "all 64 on it")
    local x, y = spot(shown)
    -- The game moves only that slot's 20 into the bags.
    local taken = shown:GetID()
    world.items[6][taken] = nil
    world.items[1][5] = { iconFileID = 700, stackCount = 20, quality = 1, hyperlink = "|Hitem:70|h", itemID = 70, itemName = "Clam" }
    world.items[6][taken] = { iconFileID = 700, stackCount = 20, quality = 1, hyperlink = "|Hitem:70|h", itemID = 70, itemName = "Clam", isLocked = true }
    stub.FireEvent("ITEM_LOCK_CHANGED", 6, taken)
    world.items[6][taken] = nil
    stub.FireEvent("BAG_UPDATE", 6)
    stub.FireEvent("BAG_UPDATE", 1)
    stub.FireEvent("ITEM_LOCK_CHANGED", 6, taken)
    stub.FireEvent("PLAYERBANKSLOTS_CHANGED", taken)
    stub.FireEvent("BAG_UPDATE_DELAYED")
    stub.RunTimers()
    local now
    for slot = 2, 5 do
        local b = set.buttons[6][slot]
        if b:IsShown() and world.items[6][slot] then now = b end
    end
    T.truthy(now, "another stack of it shows in the bank")
    T.eq(now.calls.count, 44, "with the 44 left")
    T.deq({ spot(now) }, { x, y }, "in the same spot")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bank: stacks that only combine on a later eased layout, one taken out: the next one shows", function()
    local function spot(btn)
        local _, _, _, x, y = btn:GetPoint(1)
        return x, y
    end
    local ns = bankLogin()
    categoryWorld()
    for slot, n in pairs({ [2] = 20, [3] = 20, [4] = 20, [5] = 4 }) do
        world.items[6][slot] = { iconFileID = 700, stackCount = n, quality = 1, hyperlink = "|Hitem:70|h", itemID = 70, itemName = "Clam" }
    end
    DaylightUI:Set("Bags", "view", "categories")
    stub.RunTimers()
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    local set = ns.Bank.set
    local function shownClams()
        local out = {}
        for slot = 2, 5 do
            local b = set.buttons[6][slot]
            if b:IsShown() and world.items[6][slot] then out[#out + 1] = b end
        end
        return out
    end
    T.eq(#shownClams(), 4, "stack size not known yet: four stacks apart")
    -- The stack size loads, and something new lands in the bank: one eased layout.
    world.maxStack[70] = 20
    world.items[6][6] = { iconFileID = 113, stackCount = 1, quality = 1, hyperlink = "|Hitem:13|h", itemID = 13 }
    stub.FireEvent("BAG_UPDATE", 6)
    stub.FireEvent("BAG_UPDATE_DELAYED")
    stub.RunOnUpdate(DaylightUI.Motion.Driver(), 2)
    local list = shownClams()
    local pile
    for _, b in ipairs(list) do if b.calls.count == 64 then pile = b end end
    T.truthy(pile, "now combined: 64 on one tile")
    local x, y = spot(pile)
    world.items[6][pile:GetID()] = nil
    world.items[1][5] = { iconFileID = 700, stackCount = 20, quality = 1, hyperlink = "|Hitem:70|h", itemID = 70, itemName = "Clam" }
    stub.FireEvent("BAG_UPDATE", 6)
    stub.FireEvent("BAG_UPDATE", 1)
    stub.FireEvent("BAG_UPDATE_DELAYED")
    stub.RunOnUpdate(DaylightUI.Motion.Driver(), 2)
    local now
    for _, b in ipairs(shownClams()) do
        local bx, by = spot(b)
        if bx == x and by == y then now = b end
    end
    T.truthy(now, "another stack takes the spot")
    T.eq(now.calls.count, 44, "with the 44 left")
    T.eq(now:GetAlpha(), 1, "and it can be seen")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags: junk you've just looted is sold too", function()
    local ns = catLogin()
    local sold = {}
    C_Container.UseContainerItem = function(bag, slot) sold[#sold + 1] = bag .. ":" .. slot end
    local getInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(link)
        if link == "|Hitem:2|h" then return "name", link, 0, 1, 1, "", "", 20, "", 1, 25, 0, 0, 0 end
        return getInfo(link)
    end
    _G.C_NewItems = { IsNewItem = function(bag, slot) return bag == 0 and slot == 2 end }
    stub.FireEvent("MERCHANT_SHOW")
    for _ = 1, 5 do stub.RunTimers() end
    T.eq(table.concat(sold, ","), "0:2", "sold though it's still Recent")
    _G.C_NewItems = nil
end)

T.test("bank: deposit reagents only where the bank takes it", function()
    local ns = bankLogin()
    local f = ns.bank
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    T.truthy(f.depositButton:IsShown(), "the character bank takes it")
    for _, t in ipairs(f.bankTabs) do if t.bankType == 2 then t:GetScript("OnClick")(t) end end
    T.falsy(f.depositButton:IsShown(), "the account bank doesn't here")
end)

-- Buying a tab. C_Bank.PurchaseBankTab is restricted (HasRestrictions). The
-- game's CONFIRM_BUY_BANK_TAB pop-up (Camelot/BankFrame.lua) calls it with its
-- data.bankType. Shown from addon code, that data is tainted and the game blocks
-- the call ("the game blocked PurchaseBankTab()"). A secure macro button's /run
-- counts as the game running it from a click.
T.test("bank: Buy tab is the game's own purchase button (its pop-up buys, never our code)", function()
    local ns, bank = bankLogin()
    local f = ns.bank
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    T.truthy(f.buyTab:IsShown())
    T.eq(f.buyTab.__template, "BankPanelPurchaseButtonScriptTemplate", "made from the game's template")
    T.eq(f.buyTab:GetAttribute("overrideBankType"), 0, "told which bank")
    T.truthy(string.find(f.buyTab.text:GetText(), "Buy tab: ", 1, true), "with the cost")
    T.noerror(function() f.buyTab:GetScript("OnClick")(f.buyTab) end)
    T.eq(bank.calls.gamePopup, 0, "the game's pop-up for the character bank")
end)

-- ---------------------------------------------------------------------
-- Speed: what a change in the bags costs (loot, skill points, the bank)
-- ---------------------------------------------------------------------

local function entryOf(groups, btn)
    for _, g in ipairs(groups) do
        for _, e in ipairs(g.entries or {}) do
            if e.button == btn then return e end
        end
    end
end

T.test("bags speed: a categories layout after loot reads each slot from the game once", function()
    local ns = login({ view = "categories" })
    local f = open(ns)
    local get = C_Container.GetContainerItemInfo
    local reads = 0
    C_Container.GetContainerItemInfo = function(...) reads = reads + 1; return get(...) end
    ns.Window.Relayout(f, true, true)   -- the same slots, only their items moved (loot)
    C_Container.GetContainerItemInfo = get
    T.truthy(reads > 0, "the layout read the slots")
    T.truthy(reads <= #f.set.Slots(), "at most one read per slot, got " .. reads .. " for " .. #f.set.Slots())
    -- Outside a layout every read asks the game again.
    reads = 0
    C_Container.GetContainerItemInfo = function(...) reads = reads + 1; return get(...) end
    ns.Items.InfoAt(0, 1); ns.Items.InfoAt(0, 1)
    C_Container.GetContainerItemInfo = get
    T.eq(reads, 2, "nothing kept once the layout is done")
end)

T.test("bags speed: each layout fills a slot's facts again instead of making new ones", function()
    local ns = login({ view = "categories" })
    local f = open(ns)
    local btn = ns.Bags.buttons[0][1]
    local first = entryOf(ns.Layout.Groups(f.Cfg(), f), btn)
    local second = entryOf(ns.Layout.Groups(f.Cfg(), f), btn)
    T.truthy(first and second, "the slot is in a group")
    T.eq(second.facts, first.facts, "the same facts table")
    T.eq(second.facts.count, 5)
    T.eq(second.facts.link, "|Hitem:1|h")
    -- A changed slot reads as its new item.
    world.items[0][1] = { iconFileID = 104, stackCount = 1, quality = 2, hyperlink = "|Hitem:4|h", isBound = false }
    local third = entryOf(ns.Layout.Groups(f.Cfg(), f), btn)
    T.eq(third.facts.link, "|Hitem:4|h")
    T.eq(third.facts.count, 1)
    T.eq(third.facts.bindType, 2, "its own item's bind type")
end)

T.test("bags speed: an item's own facts are read once per link, not on every layout", function()
    local ns = login({ view = "categories" })
    local f = open(ns)
    local info = C_Item.GetItemInfo
    local asked = 0
    -- A loaded item answers with its stack size, as in game (the fake world's default doesn't).
    C_Item.GetItemInfo = function(link)
        asked = asked + 1
        return "name", link, 1, 1, 1, "", "", 20, "", 1, 1, 0, 0, 0
    end
    ns.Layout.Groups(f.Cfg(), f)
    local first = asked
    asked = 0
    ns.Layout.Groups(f.Cfg(), f)
    local second = asked
    C_Item.GetItemInfo = info
    -- Only items still loading are asked again.
    T.truthy(first > second, "fewer the second time: " .. first .. " then " .. second)
end)

T.test("bags speed: a skill point reads again only the items that were red; an unlearned skill reads all", function()
    local ns = login()
    local RED, WHITE = { r = 1, g = 0.125, b = 0.125 }, { r = 1, g = 1, b = 1 }
    local level, asked = { ["0:4"] = RED }, 0
    C_Item.GetItemInfoInstant = function() return 1, "Armor", "Cloth", "", 1, 4, 1 end
    C_Item.IsEquippableItem = function() return true end
    C_Item.GetItemSpell = function() return nil end
    _G.C_TooltipInfo = { GetBagItem = function(bag, slot)
        asked = asked + 1
        return { lines = { { leftText = "Item", leftColor = WHITE },
                           { leftText = "Requires Level 20", leftColor = level[bag .. ":" .. slot] or WHITE } } }
    end }
    _G.DURABILITY_TEMPLATE = "Durability %d / %d"
    local skills = 5
    local oldSkills = _G.C_SkillInfo
    _G.C_SkillInfo = { GetNumSkillLines = function() return skills end }
    open(ns)
    local bad = ns.Bags.buttons[0][4]
    T.truthy(bad.dluiUnusable, "red to begin with")
    stub.FireEvent("SKILL_LINES_CHANGED")   -- the first look: everything, as before
    stub.RunTimers()
    local gear = asked
    asked = 0
    stub.FireEvent("SKILL_LINES_CHANGED")
    stub.RunTimers()
    T.eq(asked, 1, "a skill point: only the red item's tooltip is read again")
    T.truthy(bad.dluiUnusable, "still red")
    level["0:4"] = nil
    stub.FireEvent("SKILL_LINES_CHANGED")
    stub.RunTimers()
    T.falsy(bad.dluiUnusable, "the skill it needed came: usable")
    asked = 0
    skills = 4   -- a profession unlearned
    stub.FireEvent("SKILL_LINES_CHANGED")
    stub.RunTimers()
    T.truthy(asked >= 3, "a skill gone: every item is read again, got " .. asked)
    T.truthy(gear >= 3, "the first look read every item: " .. gear)
    _G.C_SkillInfo, _G.C_TooltipInfo = oldSkills, nil
end)

T.test("bags speed: saving again keeps the saved records of what didn't change", function()
    local ns = bankLogin()
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    local inv = DaylightUI.DB.Character().inventory
    local tab, rec = inv.bank[1], inv.bank[1].items[1]
    ns.Saved.SaveBank()
    T.eq(inv.bank[1], tab, "nothing changed: the same saved tab")
    world.items[6][2] = { iconFileID = 602, stackCount = 1, quality = 1, hyperlink = "|Hitem:62|h", itemID = 62 }
    ns.Saved.SaveBank()
    T.truthy(inv.bank[1] ~= tab, "a tab that changed is saved anew")
    T.eq(inv.bank[1].items[1], rec, "the slot that stayed keeps its record")
    T.eq(inv.bank[1].items[2][1], "|Hitem:62|h", "the new item saved")
    T.eq(inv.bank[1].items[1][1], "|Hitem:61|h")
    -- The bags too.
    ns.Saved.SaveBags()
    local bags = inv.bags[1]
    T.truthy(bags, "the bags saved")
    ns.Saved.SaveBags()
    T.eq(inv.bags[1], bags, "the same saved bag")
    world.items[0][1].stackCount = 6
    ns.Saved.SaveBags()
    T.eq(inv.bags[1].items[1][2], 6, "a count that moved is saved")
    world.items[0][1].stackCount = 5
end)

T.test("bags speed: loot and gold wait on one fixed function, no new closure each time", function()
    local ns = bankLogin()
    local after = C_Timer.After
    local fns = {}
    C_Timer.After = function(delay, fn) fns[#fns + 1] = fn; return after(delay, fn) end
    ns.Saved.SaveBagsSoon()
    ns.Saved.SaveBagsSoon()
    C_Timer.After = after
    T.eq(#fns, 2)
    T.truthy(rawequal(fns[1], fns[2]), "the same function for both waits")
    stub.RunTimers()
    T.truthy(DaylightUI.DB.Character().inventory.bags, "still saved once the waits end")
end)

T.test("bank speed: opening lays it out once, not again a frame later", function()
    local ns = bankLogin()
    DaylightUI:Set("Bags", "bank.view", "categories")
    stub.RunTimers()
    local lays = 0
    local relayout = ns.Window.Relayout
    local function counting(f, ...)
        if f == ns.bank then lays = lays + 1 end
        return relayout(f, ...)
    end
    ns.Window.Relayout = counting
    stub.FireEvent("BANKFRAME_OPENED")
    stub.RunTimers()
    ns.Window.Relayout = relayout
    T.eq(lays, 1, "one layout for the opening")
    T.eq(ns.bank.set.Slots()[1].button.dluiTexture, 601, "filled")
    -- A tab that arrives late still lays it out again.
    world.sizes[7] = 6
    lays = 0
    ns.Window.Relayout = counting
    ns.Bank.Reread()
    stub.RunTimers()
    ns.Window.Relayout = relayout
    T.truthy(lays >= 1, "a new size: laid out again")
end)

T.test("bags: retail's gear that is Warbound until equipped says WuE", function()
    stub.Load({ bags = true, game = "retail", before = function()
        setup()
        _G.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
        C_Item.DoesItemExist = function() return true end
        C_Item.IsBoundToAccountUntilEquip = function(at) return at.bag == 0 and at.slot == 5 end
    end })
    stub.RunTimers()
    local ns = stub.bags
    local btn = CreateFrame("Button", nil, UIParent)
    ns.Items.Dress(btn)
    ns.Items.Details(btn, world.items[0][5], 0, 5)
    T.eq(ns.Items.Parts(btn).bind:GetText(), "WuE")
    ns.Items.Details(btn, world.items[0][4], 0, 4)
    T.eq(ns.Items.Parts(btn).bind:GetText(), "BoE", "the others as before")
    ns.Items.Details(btn, nil, 0, 7)
    T.eq(ns.Items.Parts(btn).bind:GetText(), "", "an empty slot")
end)

-- Item levels on gear: on for everyone on retail, off on Forever until turned on.
T.test("bags: item levels are on for a new retail profile and off on Forever", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local on = game == "retail"
        local DUI = stub.Load({ bags = true, game = on and "retail" or nil, before = setup })
        stub.RunTimers()
        for _, key in ipairs({ "showLevel", "bank.showLevel", "viewer.showLevel" }) do
            T.eq(DUI:Get("Bags", key), on, game .. " " .. key)
        end
        DUI.Profiles.Create("Fresh")
        DUI.DB.Init()
        local bags = DUI.DB.Fill(DaylightUIDB.profileData.Fresh).modules.Bags
        T.eq(bags.showLevel, on, game .. ": a profile made later, after a reload")
        T.falsy(bags.bank.ownLook, game .. ": the bank still follows the bags")
    end
end)

T.test("bags: item levels come on for retail players from before too, and a saved off stays off", function()
    local Check = require("release_check")
    local KEYS = { "showLevel", "bank.showLevel", "viewer.showLevel" }
    local function load(saved, game)
        local DUI = stub.Load({ bags = true, game = game, before = function() setup(); _G.DaylightUIDB = saved end })
        stub.RunTimers()
        return DUI
    end
    for game, from in pairs({ retail = "release_data_retail", forever = "release_data" }) do
        local on = game == "retail"
        local DUI = load(Check.Copy(require(from).saved), on and "retail" or nil)
        for _, key in ipairs(KEYS) do T.eq(DUI:Get("Bags", key), on, game .. " " .. key) end
        T.falsy(DUI:Get("Bags", "bank.ownLook"), game .. ": the bank still follows the bags")
        DUI:Set("Bags", "showLevel", not on)
        stub.FireEvent("PLAYER_LOGOUT")
        DUI = load(Check.Copy(_G.DaylightUIDB), on and "retail" or nil)
        T.eq(DUI:Get("Bags", "showLevel"), not on, game .. ": the player's own pick stays")
    end
end)

-- An older cloak on retail: its link still gives the level from before the game scaled
-- old gear down (541), the item itself is 79, as its tooltip says.
T.test("bags: a retail item shows the level its tooltip says, not the one in its link", function()
    local LINK = "|Hitem:4|h"
    local lines, reads = nil, 0
    local ns
    local DUI = stub.Load({ bags = true, game = "retail", before = function()
        setup()
        _G.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
        C_Item.DoesItemExist = function() return true end
        C_Item.IsBoundToAccountUntilEquip = function() return false end
        C_Item.GetItemInfoInstant = function(link)
            if link == LINK or link == 4 then return 4, "Armor", "Cloth", "INVTYPE_CLOAK", 1, 4, 1 end
            return 1, "Misc", "Junk", "", 1, 15, 0
        end
        C_Item.GetDetailedItemLevelInfo = function(link) if link == LINK then return 541, false, 541 end end
        C_Item.GetCurrentItemLevel = function(at) if at.bag == 0 and at.slot == 4 then return 80 end end
        _G.C_TooltipInfo = { GetBagItem = function(bag, slot)
            if bag == 0 and slot == 4 then reads = reads + 1; return lines and { lines = lines } end
        end }
    end })
    stub.RunTimers()
    ns = stub.bags
    local info = world.items[0][4]
    local btn = CreateFrame("Button", nil, UIParent)
    ns.Items.Dress(btn)
    local function shown() ns.Items.Details(btn, info, 0, 4); return ns.Items.Parts(btn).level:GetText() end
    T.eq(shown(), "80", "no tooltip yet: the item in the slot is asked, not its link")
    lines = { { type = 22, leftText = "Swarmcaller's Shroud" }, { type = 31, leftText = "|cffffd100Item Level 79 (541)|r" } }
    T.eq(shown(), "79", "the tooltip's own number")
    T.eq(ns.Search.Facts(0, 4, info).itemLevel, 79, "searching and sorting go by it too")
    local n = reads
    shown()
    T.eq(reads, n, "read once per item")
    lines = { { type = 31, leftText = "Item Level 81" } }
    stub.FireEvent("PLAYER_LEVEL_UP", 81)
    T.eq(shown(), "81", "a new level: asked again")
    -- Saved for the other characters' view, where only the link would be left.
    ns.Saved.SaveBags()
    local rec
    for _, c in ipairs(DUI.DB.Character().inventory.bags) do
        for _, r in pairs(c.items) do if r[1] == LINK then rec = r end end
    end
    T.eq(rec and rec[6], 81, "the saved copy keeps the real level")
    _G.C_TooltipInfo = nil
end)
