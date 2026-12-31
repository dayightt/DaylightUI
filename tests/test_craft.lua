local stub = require("stub")
local PW = require("craftworld")

-- The profession window (Craft/).

local function load(spec)
    stub.Load({ before = PW.world(spec) })
    return stub.craft
end

-- One frame of the world: timers, the follower's look, the moves.
local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

local function open(ns, skillLine)
    PW.Open(skillLine or 197)
    frame(20)
    return ns.Window.frame
end

local function page(ns) return ns.Window.frame.pages.recipes end

-- The pieces a stack holds on show, of one kind (lines, heads, tiles).
local function shown(stack, field)
    local out = {}
    for _, b in ipairs(stack.used) do
        if b:IsShown() and b[field] then out[#out + 1] = b end
    end
    return out
end

local function names(ns)
    local out = {}
    for _, b in ipairs(shown(page(ns).list.stack, "lineSpec")) do out[#out + 1] = b.name:GetText() end
    return table.concat(out, ", ")
end

local function heads(ns)
    local out = {}
    for _, b in ipairs(shown(page(ns).list.stack, "isSection")) do out[#out + 1] = b.text:GetText() end
    return table.concat(out, ", ")
end

T.test("craft: on by default", function()
    stub.Load({ before = function() PW.world({})(); DaylightUIDB = nil end })
    T.eq(DaylightUI.craftOwnWindow, true)
    T.truthy(stub.craft.Window.frame, "built")
end)

T.test("craft: switched off, the game's window stays the game's", function()
    local ns = load({ enabled = false })
    T.eq(DaylightUI.craftOwnWindow, false)
    T.isnil(ns.Window.frame, "nothing built")
    PW.Open(197)
    frame(5)
    T.eq(ProfessionsFrame:GetParent(), UIParent, "not parked")
    T.truthy(ProfessionsFrame:IsVisible(), "the game's own window shows")
end)

T.test("craft: ours opens in the game's place for the open profession", function()
    local ns = load()
    T.eq(DaylightUI.craftOwnWindow, true)
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "ours open")
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's frame is held aside")
    T.isnil(stub.ClipAncestor(ProfessionsFrame), "never under a clipping frame")
    T.eq(ProfessionsFrame:IsVisible(), true)
    T.deq(ns.Window.home, { 16, -116 }, "the game's left panel spot, read from its anchor")
    T.truthy(ProfessionsFrame:IsShown(), "the game's frame still counts as shown")
    T.eq(f.title:GetText(), "Tailoring")
    T.eq(f.sub:GetText(), "Skill 148 / 225")
    local lo, hi = f.skill:GetMinMaxValues()
    T.eq(hi, 225, "the skill bar's range")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- From a player's report: ItemTree's "View in ItemTree" button (on UIParent,
-- pinned inside ProfessionsFrame's top right and shown while that IsShown) floated
-- alone where the parked game window sat.
T.test("craft: the game's parked window sits just above ours, so another addon's button pinned to it stands on ours", function()
    local ns = load()
    local f = open(ns)
    local g = ProfessionsFrame
    local _, rel, rp, x, y = g:GetPoint(1)
    T.eq(rel, f, "pinned to ours")
    T.eq(rp, "TOPRIGHT"); T.eq(x, 0)
    T.near(y, ns.Window.LIFT * UIParent:GetEffectiveScale() / g:GetEffectiveScale(), 0.01, "just above ours")
    local _, frel = f:GetPoint(1)
    T.truthy(frel ~= g, "ours isn't hung from it (a loop)")
    T.falsy(DaylightUI.Win.Followers.Away(ns.Window.follow, "craft"), "not taken for another addon's")
    -- The game places its window again (another panel opened), and it's pinned back.
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 400, -100)
    frame(1)
    local _, rel2 = g:GetPoint(1)
    T.eq(rel2, f, "pinned again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- From a player's report: "the game blocked ProfessionsFrame:ClearAllPoints() ...
-- combat lockdown: true", from Craft.Pin each frame of a fight. The game's window is
-- protected, so nobody places it in a fight.
T.test("craft: in a fight the game's parked window is left where it is, pinned again after", function()
    local ns = load()
    local f = open(ns)
    local g = ProfessionsFrame
    g.__protected = true
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 400, -100)
    stub.secure = true
    stub.EnterCombat()
    frame(2)
    local _, rel = g:GetPoint(1)
    T.eq(rel, UIParent, "not touched in the fight")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.LeaveCombat()
    frame(1)
    local _, rel2 = g:GetPoint(1)
    T.eq(rel2, f, "pinned once the fight is over")
    stub.secure = nil
end)

-- From a player's report: "the game blocked DaylightUICraft:Hide()", closing it
-- when attacked while tailoring. The game's protected window was pinned to this one,
-- which made this one protected too.
T.test("craft: closes in a fight, the game's window let go of it as the fight starts", function()
    local ns = load()
    local f = open(ns)
    local g = ProfessionsFrame
    g.__protected = true
    g.GetRight = function() return 900 end
    g.GetTop = function() return 700 end
    ns.Window.Pin(nil, g)
    local _, rel = g:GetPoint(1)
    T.eq(rel, f, "pinned out of a fight")
    stub.secure = true
    stub.EnterCombat()
    local p, rel2, rp, x, y = g:GetPoint(1)
    T.deq({ p, rel2, rp, x, y }, { "TOPRIGHT", UIParent, "BOTTOMLEFT", 900, 700 }, "let go as the fight starts, staying where it was")
    T.falsy(f:IsProtected(), "this window isn't protected in the fight")
    ns.Window.Close()
    frame(30)
    T.falsy(f:IsShown(), "closed")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.LeaveCombat()
    stub.secure = nil
end)

T.test("craft: a tab for each profession with a crafting window, the open one picked", function()
    local ns = load()
    local f = open(ns)
    T.eq(#f.tabs, 2, "Tailoring and Cooking; Herbalism has no crafting window")
    T.eq(f.tabs[1].text:GetText(), "Tailoring")
    T.eq(f.tabs[2].text:GetText(), "Cooking")
    T.eq(f.tab, 197, "the open profession's tab picked")
end)

-- A player had Cooking in front of their two main professions. A tab dragged to a
-- new spot stays there for this character, the others glide aside while it moves,
-- and letting go never counts as a click on the tab.
T.test("craft: a tab dragged to the front stays there for this character; the others glide aside", function()
    local ns = load()
    local f = open(ns)
    local Win = DaylightUI.Win
    local right = f.headerRight or f.close
    right.GetLeft = function() return 600 end   -- the fake game lays nothing out
    local s = f:GetEffectiveScale()
    local tail, cook = f.tabs[1], f.tabs[2]
    local function at(b) local _, _, _, x = b:GetPoint(1); return x end
    local gap = Win.TAB_GAP
    local cookMid = -gap - cook:GetWidth() / 2
    stub.cursorPos = { (600 + cookMid) * s, 0 }
    T.truthy(cook:GetScript("OnDragStart"), "a tab can be dragged")
    cook:GetScript("OnDragStart")(cook, "LeftButton")
    stub.cursorPos = { (600 - 1000) * s, 0 }
    Win.TabDragMove(f)
    local tailFrom = -gap - cook:GetWidth() - gap
    T.near(at(tail), tailFrom, 0.5, "Tailoring starts where it was drawn, no jump")
    frame(2)
    T.truthy(at(tail) > tailFrom + 0.5 and at(tail) < -gap - 0.5, "and glides aside: " .. at(tail))
    frame(20)
    T.near(at(tail), -gap, 0.5, "Tailoring now rightmost")
    cook:GetScript("OnDragStop")(cook)
    cook:Click()
    T.eq(#PW.Calls("OpenTradeSkill"), 0, "letting go isn't a click")
    frame(20)
    T.eq(f.tabs[1].text:GetText(), "Cooking")
    T.eq(f.tabs[2].text:GetText(), "Tailoring")
    T.deq(DaylightUI.DB.Character().craftOrder, { 185, 197 }, "saved for this character")
    T.eq(ns.Data.Tabs()[1].name, "Cooking", "every list of tabs reads the order")
    ns.Window.tabs = nil
    ns.Window.MakeTabs(f)
    T.eq(f.tabs[1].text:GetText(), "Cooking", "rebuilt tabs keep it")
    stub.Advance(1)
    f.tabs[1]:Click()
    T.eq((PW.Calls("OpenTradeSkill")[1] or {})[1], 185, "a click after it still switches")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Out of combat the mouse sits on a secure caster laid over the tab, so the drag
-- starts there. Its release must not cast the profession.
T.test("craft: a tab dragged from its secure caster moves too, and the release casts nothing", function()
    local ns = load()
    local f = open(ns)
    local Win = DaylightUI.Win
    local right = f.headerRight or f.close
    right.GetLeft = function() return 600 end
    local s = f:GetEffectiveScale()
    local cook = f.tabs[2]
    cook.GetLeft, cook.GetBottom = function() return 560 end, function() return 500 end
    cook:GetScript("OnEnter")(cook)
    local b = _G.DaylightUICraftTab
    T.truthy(b and b:IsShown() and b:GetAttribute("type1") == "spell", "the caster is over Cooking")
    stub.cursorPos = { (600 - Win.TAB_GAP - 5) * s, 0 }
    b:GetScript("OnDragStart")(b, "LeftButton")
    T.falsy(b:GetAttribute("type1"), "the caster casts nothing while a tab is dragged")
    stub.cursorPos = { (600 - 1000) * s, 0 }
    Win.TabDragMove(f)
    b:GetScript("OnLeave")(b)
    b:GetScript("OnDragStop")(b)
    frame(20)
    T.eq(f.tabs[1].text:GetText(), "Cooking", "moved")
    T.deq(DaylightUI.DB.Character().craftOrder, { 185, 197 })
    T.eq(#PW.Calls("CastSpell"), 0, "nothing cast")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: a new profession keeps its place among the saved order", function()
    local profs = PW.Sample()
    profs[#profs + 1] = { name = "First Aid", skillLine = 129, icon = 135966, spellID = 3273, rank = 1, max = 75, recipes = {} }
    local ns = load({ profs = profs })
    DaylightUI.DB.Character().craftOrder = { 185, 197 }
    local names = {}
    for _, t in ipairs(ns.Data.Tabs()) do names[#names + 1] = t.name end
    T.eq(table.concat(names, ", "), "Cooking, Tailoring, First Aid")
    DaylightUI.DB.Character().craftOrder = { 129, 197 }
    names = {}
    for _, t in ipairs(ns.Data.Tabs()) do names[#names + 1] = t.name end
    T.eq(table.concat(names, ", "), "First Aid, Cooking, Tailoring", "Cooking (not saved) keeps its spot")
end)

T.test("craft: learned recipes under their categories, in the game's order", function()
    local ns = load()
    open(ns)
    T.eq(heads(ns), "MATERIALS, CLOTH ARMOR")
    T.eq(names(ns), "Bolt of Silk Cloth, Bolt of Linen Cloth, Azure Silk Hood, Brown Linen Shirt", "Red Woolen Bag isn't learned")
end)

T.test("craft: a recipe's name in its difficulty color, the count you can make in the accent", function()
    local ns = load()
    open(ns)
    local L = ns.List.lines
    T.rgb({ L[101].name:GetTextColor() }, ns.Data.Color(0))
    T.rgb({ L[104].name:GetTextColor() }, DaylightUI.Style.INK.OFF, "trivial: dimmed warm, not the game's gray")
    T.eq(L[101].value:GetText(), "1", "5 silk bolts / 2, 3 thread / 2")
    T.rgb({ L[101].value:GetTextColor() }, { DaylightUI.Style.Accent() })
    T.eq(L[103].value:GetText(), "", "nothing to make: no number")
    T.eq(L[101].sub:GetText(), "2 Bolt of Silk Cloth, 2 Fine Thread", "the materials under the name")
end)

T.test("craft: Rarity colors: the chip turns names to what they make's rarity and back, and is remembered", function()
    local ns = load()
    open(ns)
    local pane = page(ns).list
    local Parts = DaylightUI.Win.Parts
    T.eq(pane.rarity.on, nil, "off by default: the skill-up colors")
    T.rgb({ ns.List.lines[101].name:GetTextColor() }, ns.Data.Color(0))
    pane.rarity:Click()
    frame(20)
    T.eq(pane.rarity.on, true, "lit")
    T.eq(DaylightUI:Get("Professions", "rarityNames"), true, "kept in the settings")
    T.rgb({ ns.List.lines[101].name:GetTextColor() }, { Parts.QualityColor(2) }, "an uncommon item's green")
    T.rgb({ ns.List.lines[104].name:GetTextColor() }, { Parts.QualityColor(1) }, "a trivial recipe isn't dimmed now")
    T.eq(ns.Data.SkillsUp(ns.List.data.byID[104]), false, "the Skill-ups chip still knows")
    pane.rarity:Click()
    frame(20)
    T.eq(pane.rarity.on, nil)
    T.rgb({ ns.List.lines[101].name:GetTextColor() }, ns.Data.Color(0), "and back")
end)

T.test("craft: Rarity colors: what makes no item stays white, the options switch moves the chip", function()
    local ns = load()
    T.rgb(ns.Data.NameColor({ id = 999999, difficulty = 0 }, true), DaylightUI.Style.INK.TITLE)
    open(ns)
    DaylightUI:Set("Professions", "rarityNames", true)
    frame(20)
    T.eq(page(ns).list.rarity.on, true)
    T.rgb({ ns.List.lines[101].name:GetTextColor() }, { DaylightUI.Win.Parts.QualityColor(2) })
end)

T.test("craft: the first recipe is picked and shown on the right", function()
    local ns = load()
    open(ns)
    T.eq(ns.Window.Picked(), 102, "the first line")
    T.truthy(ns.List.lines[102].pick:IsShown(), "lit")
    local right = page(ns).recipe.stack
    local top = shown(right, "lineSpec")[1]
    T.eq(top.name:GetText(), "Bolt of Silk Cloth")
    T.eq(top.sub:GetText(), "Usually a skill point")
    T.eq(top.value:GetText(), "You can make 2")
    local tiles = shown(right, "spec")
    T.eq(tiles[1].name:GetText(), "Silk Cloth")
    T.eq(tiles[1].sub:GetText(), "8 / 4")
    T.rgb({ tiles[1].sub:GetTextColor() }, DaylightUI.Style.INK.GOOD)
end)

T.test("craft: a click picks another recipe; short materials in the bad color", function()
    local ns = load()
    open(ns)
    ns.List.lines[104]:Click()
    frame(10)
    T.eq(ns.Window.Picked(), 104)
    T.truthy(ns.List.lines[104].pick:IsShown())
    T.falsy(ns.List.lines[102].pick:IsShown(), "the old one goes out")
    local right = page(ns).recipe.stack
    T.eq(shown(right, "lineSpec")[1].value:GetText(), "Missing materials")
    local tile = shown(right, "spec")[1]
    T.eq(tile.sub:GetText(), "1 / 2")
    T.rgb({ tile.sub:GetTextColor() }, DaylightUI.Style.INK.BAD)
end)

T.test("craft: a material you can make jumps to its recipe; one you can't stays put", function()
    local ns = load()
    open(ns)
    ns.List.lines[101]:Click()
    frame(10)
    local right = page(ns).recipe.stack
    local bolt, thread
    for _, t in ipairs(shown(right, "spec")) do
        if t.name:GetText() == "Bolt of Silk Cloth" then bolt = t end
        if t.name:GetText() == "Fine Thread" then thread = t end
    end
    T.truthy(bolt and thread, "both materials shown")
    thread:Click()
    frame(10)
    T.eq(ns.Window.Picked(), 101, "a bought material: nothing to jump to")
    bolt:Click()
    frame(10)
    T.eq(ns.Window.Picked(), 102, "Bolt of Silk Cloth: its recipe")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: what a recipe requires, met or not", function()
    local ns = load()
    open(ns, 185)
    local texts = {}
    for _, b in ipairs(page(ns).recipe.stack.used) do
        if b:IsShown() and b.text and not b.isSection and not b.lineSpec then texts[#texts + 1] = b.text:GetText() end
    end
    local all = table.concat(texts, "\n")
    T.truthy(all:find("Cooking Fire", 1, true), all)
end)

T.test("craft: the chips and the search filter the list", function()
    local ns = load()
    open(ns)
    local list = page(ns).list
    list.skill:Click()
    T.eq(names(ns), "Bolt of Silk Cloth, Azure Silk Hood", "Skill-ups: the gray ones go")
    list.skill:Click()
    list.mats:Click()
    T.eq(names(ns), "Bolt of Silk Cloth, Azure Silk Hood", "Have materials")
    list.mats:Click()
    list.search:SetText("linen")
    ns.List.Search("linen")
    T.eq(names(ns), "Bolt of Linen Cloth, Brown Linen Shirt")
    ns.List.Search("nothing like it")
    T.truthy(list.note:IsShown())
    T.eq(list.note:GetText(), "No recipes match.")
    ns.List.Search("")
    T.falsy(list.note:IsShown())
end)

T.test("craft: a heading folds its recipes, remembered per character", function()
    local ns = load()
    open(ns)
    local head = shown(page(ns).list.stack, "isSection")[1]
    head:Click()
    T.eq(heads(ns), "MATERIALS, CLOTH ARMOR")
    T.eq(names(ns), "Azure Silk Hood, Brown Linen Shirt")
    T.eq(DaylightUI.DB.Character().craftFolds["Tailoring:Materials"], true)
    T.eq(shown(page(ns).list.stack, "isSection")[1].state:GetText(), "+")
end)

T.test("craft: a tab opens that profession in the game, ours follows", function()
    local ns = load()
    local f = open(ns)
    f.tabs[2]:Click()
    T.eq(PW.Calls("OpenTradeSkill")[1][1], 185)
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f), "still open")
    T.eq(f.title:GetText(), "Cooking")
    T.eq(names(ns), "Charred Wolf Meat")
    T.eq(f.tab, 185)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Herbalism's crafting (Gardening) opens only from its spell, and so does Fishing's.
-- A tab casts its profession's spell through a secure button laid over it out of
-- combat, as the game's own tab casts it.
T.test("craft: a tab casts its profession's spell, so Herbalism's Gardening opens too", function()
    local profs = PW.Sample()
    profs[2].craftingUI, profs[2].castOnly = nil, true
    profs[2].recipes = { { id = 301, name = "Incense Candle", cat = 20, difficulty = 1, mats = { { 2672, 1 } }, out = 2679, quality = 1 } }
    local ns = load({ profs = profs })
    local f = open(ns)
    local herb = f.tabs[2]
    T.eq(herb.text:GetText(), "Herbalism")
    herb.GetLeft = function() return 400 end
    herb.GetBottom = function() return 500 end
    herb:GetScript("OnEnter")(herb)
    local b = _G.DaylightUICraftTab
    T.truthy(b and b:IsShown(), "a secure button over the tab")
    T.eq(b:GetParent(), UIParent, "never the window's child")
    T.eq(b:GetAttribute("type1"), "spell")
    T.eq(b:GetAttribute("spell"), 2366)
    stub.Key(stub.SecureClick, b, "LeftButton", false)
    frame(20)
    T.eq(PW.Calls("CastSpell")[1][1], 2366)
    T.eq(#PW.Calls("OpenTradeSkill"), 0, "no second open from the tab's own click")
    T.eq(f.title:GetText(), "Herbalism")
    T.eq(names(ns), "Incense Candle")
    T.eq(f.tab, 182)
    -- The open profession's tab casts nothing, like the game's.
    herb:GetScript("OnEnter")(herb)
    T.falsy(b:IsShown(), "nothing over the open one")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A tab whose click opened its profession casts nothing on the next click, even
-- with the mouse still on it.
T.test("craft: a second click on the tab just picked keeps the window open", function()
    local ns = load()
    local f = open(ns)
    local cook = f.tabs[2]
    cook.GetLeft, cook.GetBottom = function() return 560 end, function() return 500 end
    cook:GetScript("OnEnter")(cook)
    local b = _G.DaylightUICraftTab
    T.eq(b:GetAttribute("spell"), 2550, "the caster is over Cooking")
    stub.Key(stub.SecureClick, b, "LeftButton", false)
    frame(20)
    T.eq(f.title:GetText(), "Cooking")
    stub.Key(stub.SecureClick, b, "LeftButton", false)
    frame(20)
    T.eq(#PW.Calls("CastSpell"), 1, "cast once")
    T.truthy(DaylightUI.Win.IsOpen(f), "still open")
    T.eq(f.title:GetText(), "Cooking")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's report: Blacksmithing's tab lit up but the window kept showing Mining,
-- until a reload. A cast that opens nothing leaves the open profession's tab picked,
-- and the next click opens the profession by its skill line.
T.test("craft: a tab whose cast opened nothing stays honest; the next click opens it", function()
    local ns = load()
    local f = open(ns)
    local cook = f.tabs[2]
    cook.GetLeft, cook.GetBottom = function() return 560 end, function() return 500 end
    cook:GetScript("OnEnter")(cook)
    local b = _G.DaylightUICraftTab
    stub.CastSpell = function() end   -- the cast goes nowhere
    stub.Key(stub.SecureClick, b, "LeftButton", false)
    frame(1)
    T.eq(f.tab, 197, "still the open profession's tab")
    T.eq(f.title:GetText(), "Tailoring")
    T.eq(#PW.Calls("OpenTradeSkill"), 0, "the cast was the try")
    stub.Key(stub.SecureClick, b, "LeftButton", false)   -- the mouse still on the tab
    frame(20)
    T.eq(PW.Calls("OpenTradeSkill")[1][1], 185, "opened by its skill line instead")
    T.eq(f.title:GetText(), "Cooking")
    T.eq(f.tab, 185)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: in a fight a tab still opens a profession by its skill line", function()
    local ns = load()
    local f = open(ns)
    stub.EnterCombat()
    local cook = f.tabs[2]
    cook:GetScript("OnEnter")(cook)
    T.falsy(_G.DaylightUICraftTab and _G.DaylightUICraftTab:IsShown(), "nothing secure in a fight")
    cook:Click()
    T.eq(PW.Calls("OpenTradeSkill")[1][1], 185)
    frame(20)
    T.eq(f.title:GetText(), "Cooking")
    stub.LeaveCombat()
end)

T.test("craft: a tab switch lifts in only the recipes, the search and chips stay still (no flash)", function()
    local ns = load()
    local f = open(ns)
    frame(40)
    local pane = page(ns).list
    f.tabs[2]:Click()
    local still, lifted = 1, 1
    for _ = 1, 40 do
        frame(1)
        for _, p in ipairs({ pane.search, pane.skill, pane.mats }) do still = math.min(still, p:GetAlpha()) end
        local row = pane.pieces and pane.pieces[1]
        if row then lifted = math.min(lifted, row:GetAlpha()) end
    end
    T.eq(f.title:GetText(), "Cooking")
    T.eq(still, 1, "the search and chips never fade")
    T.truthy(lifted < 1, "the new recipes lift in")
    T.eq(pane.pieces[1]:GetAlpha(), 1, "and land")
end)

T.test("craft: bags change, the counts follow and the pick stays", function()
    local ns = load()
    open(ns)
    ns.List.lines[104]:Click()
    PW.SetBag(2589, 6)
    frame(3)
    T.eq(ns.List.lines[104].value:GetText(), "3")
    T.eq(ns.Window.Picked(), 104)
    T.eq(shown(page(ns).recipe.stack, "lineSpec")[1].value:GetText(), "You can make 3")
end)

T.test("craft: a skill point moves the header", function()
    local ns = load()
    local f = open(ns)
    PW.SkillUp()
    frame(3)
    T.eq(f.sub:GetText(), "Skill 149 / 225")
end)

-- The game's window (Professions.GetProfessionInfo) reads the child line first and
-- the base only when there is none. The addon used to show the base's number instead.
T.test("craft: the header shows the skill the game's own window shows (child line first)", function()
    local ns = load()
    PW.state.profs[1].childRank = 160
    local f = open(ns)
    T.eq(f.sub:GetText(), "Skill 160 / 225")
    T.eq(select(2, f.skill:GetMinMaxValues()), 225)
end)

-- A skill point that only fires SKILL_LINES_CHANGED (no list update after it).
T.test("craft: a skill point with no list update still moves the header", function()
    local ns = load()
    local f = open(ns)
    PW.state.profs[1].rank = PW.state.profs[1].rank + 1
    stub.FireEvent("SKILL_LINES_CHANGED")
    frame(3)
    T.eq(f.sub:GetText(), "Skill 149 / 225")
end)

-- TradeSkillMaster (Core/UI/CraftingUI/Core.lua) clears the game's OnHide and hides
-- its window to show its own, with the profession staying open.
T.test("craft: an addon hiding the game's window with its OnHide cleared keeps the profession open", function()
    local ns = load()
    local f = open(ns)
    ProfessionsFrame:SetScript("OnHide", nil)
    HideUIPanel(ProfessionsFrame)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "ours stepped aside")
    T.eq(#PW.Calls("CloseTradeSkill"), 0)
end)

T.test("craft: the game closes, ours closes; our X closes the game's", function()
    local ns = load()
    local f = open(ns)
    PW.Close()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f))
    T.eq(#PW.Calls("CloseTradeSkill"), 1, "the game's OnHide closed the trade skill")
    open(ns)
    f.close:Click()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f))
    T.falsy(ProfessionsFrame:IsShown(), "the game's frame hidden too")
    T.eq(#PW.Calls("CloseTradeSkill"), 2)
end)

T.test("craft: the Professions key casts the profession used last (a key our code may press: OpenTradeSkill needs one)", function()
    stub.Load({ before = function() PW.world({})(); stub.bindings.TOGGLEPROFESSIONBOOK = { "K" } end })
    local ns = stub.craft
    local f = open(ns, 185)
    PW.Close()
    frame(20)
    local o = stub.overrides.K
    T.truthy(o, "K taken over for now")
    T.eq(o.click, "DaylightUICraftKey")
    local b = _G.DaylightUICraftKey
    T.deq(b.__clicks, { "AnyDown" }, "the key's press only: the up closed it again (seen in game)")
    T.eq(b:GetAttribute("useOnKeyDown"), true)
    T.eq(b:GetAttribute("type"), "spell")
    T.eq(b:GetAttribute("spell"), 2550, "Cooking's spell: used last")
    stub.Key(function() b:Click() end)
    PW.Open(185)   -- the game, as the spell is cast
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.eq(f.title:GetText(), "Cooking")
    stub.Key(function() b:Click() end)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "pressed again: it closes")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: a rebound Professions key follows; it stays ours in a fight", function()
    stub.Load({ before = function() PW.world({})(); stub.bindings.TOGGLEPROFESSIONBOOK = { "K" } end })
    local ns = stub.craft
    frame(3)
    T.truthy(stub.overrides.K)
    stub.bindings.TOGGLEPROFESSIONBOOK = { "P", "SHIFT-K" }
    stub.FireEvent("UPDATE_BINDINGS")
    T.isnil(stub.overrides.K, "the old key given back")
    T.eq(stub.overrides.P.click, "DaylightUICraftKey")
    T.eq(stub.overrides["SHIFT-K"].click, "DaylightUICraftKey")
    stub.EnterCombat()
    T.eq(stub.overrides.P.click, "DaylightUICraftKey", "kept through the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(stub.overrides.P, "still after it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the game's overview (the micro menu) opens ours with no profession; a tab click opens one", function()
    local ns = load()
    PW.Load()
    frame(3)
    PW.Overview()
    frame(20)
    local f = ns.Window.frame
    T.truthy(DaylightUI.Win.IsOpen(f), "ours, never the game's overview")
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside)
    T.eq(f.title:GetText(), "Professions")
    T.falsy(f.skill:IsShown())
    T.eq(page(ns).list.note:GetText(), "Pick a profession above.")
    T.eq(#PW.Calls("OpenTradeSkill"), 0, "nothing opened by our code alone")
    f.tabs[1]:Click()
    frame(20)
    T.eq(f.title:GetText(), "Tailoring")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The drop-down's rows while it's open.
local function menuRows()
    local W, out = DaylightUI.Widgets, {}
    for n = 1, 20 do
        local r = W.MenuRow(n)
        if r and r:IsVisible() then out[#out + 1] = r end
    end
    return out
end

T.test("craft: right-click the profession's name: Unlearn, the game's own confirm box", function()
    local ns = load()
    local f = open(ns)
    local abandoned = {}
    _G.C_SkillInfo = { AbandonSkill = function(id) abandoned[#abandoned + 1] = id end }
    T.falsy(f.unlearn, "no link in the header any more")
    f.who:GetScript("OnClick")(f.who, "RightButton")
    local rows = menuRows()
    T.eq(#rows, 1)
    rows[1]:GetScript("OnClick")(rows[1], "LeftButton")
    T.eq(stub.Asked(), "unlearn", "Daylight UI's box asks, with the game's sentence")
    T.truthy(stub.AskText():find("Tailoring", 1, true), stub.AskText())
    T.eq(#abandoned, 0, "nothing unlearned yet")
    stub.Answer(true)
    T.deq(abandoned, { 197 }, "yes unlearns it")
    f.tabs[2]:Click()
    frame(20)
    f.who:GetScript("OnClick")(f.who, "RightButton")
    T.eq(#menuRows(), 0, "Cooking is secondary: no menu")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the spell row has no Unlearn link: the X beside the name does that", function()
    local ns = load()
    open(ns)
    T.falsy(ns.Spells.row.unlearn)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the spell icons stop at the row's end", function()
    local profs = PW.Sample()
    for i = 1, 6 do
        profs[#profs + 1] = { name = "Prof" .. i, skillLine = 900 + i, icon = 136249, spellID = 9000 + i, rank = 10, max = 75, recipes = {} }
    end
    local ns = load({ profs = profs })
    open(ns)
    local row = ns.Spells.row
    local last = 0
    for i, b in ipairs(row.icons) do if b:IsShown() then last = i end end
    local right = last * (ns.Spells.ICON + ns.Spells.GAP) - ns.Spells.GAP
    local room = ns.List.W - 2 * DaylightUI.Win.Parts.EDGE   -- the row's width, since the fake game doesn't lay out two-sided anchors
    T.truthy(right <= room, "icons end at " .. right .. ", room " .. room)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- More profession spells than the row holds (a player with two professions and
-- every secondary one): the open profession's own come first, so Cooking's can
-- still be dragged from the Cooking window, and the icons shrink to fit them all.
T.test("craft: with more spells than fit, the open profession's come first and all of them show", function()
    local profs = PW.Sample()
    local cooking
    for i = 1, 4 do
        profs[#profs + 1] = { name = "Prof" .. i, skillLine = 900 + i, icon = 136249, spellID = 9000 + i, rank = 10, max = 75, recipes = {} }
        cooking = profs[#profs]
    end
    local ns = load({ profs = profs })
    open(ns, cooking.skillLine)
    local row = ns.Spells.row
    local shown = {}
    for _, b in ipairs(row.icons) do if b:IsShown() then shown[#shown + 1] = b end end
    T.eq(shown[1].spell.spellID, cooking.spellID, "the open profession's spell first")
    T.eq(#shown, #ns.Spells.Read(), "every spell has an icon")
    local last = shown[#shown]
    local _, _, _, x = last:GetPoint(1)
    local room = ns.List.W - 2 * DaylightUI.Win.Parts.EDGE
    T.truthy(x + last:GetWidth() <= room, "inside the row")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: on a controller X binds an Abilities icon (Fishing, Find Minerals) to a button, as in the spellbook", function()
    local ns = load()
    local f = open(ns)
    local row = ns.Spells.row
    local icon = row.icons[1]
    T.truthy(icon and icon:IsShown() and icon.spell, "an ability to bind")
    local function entry(key, at)
        for _, e in ipairs(DaylightUI.Pad.Entries(f)) do
            if e.key == key and (not e.when or e.when(at)) then return e end
        end
    end
    local x = entry("X", icon)
    T.eq(x.label, CONTEXT_ACTION_LABEL_BIND_TO_GAMEPAD_ACTION_BAR or DaylightUI.L["Bind"], "X says Bind on an ability")
    local got
    local wasBind = DaylightUI.Pad.BindAction
    DaylightUI.Pad.BindAction = function(spec) got = spec end
    x.run(icon)
    DaylightUI.Pad.BindAction = wasBind
    T.truthy(got, "the bind prompt comes up")
    T.eq(got.name, icon.spell.name)
    T.eq(got.icon, icon.spell.icon)
    got.pickup()
    local up = PW.Calls("PickupSpellBookItem")
    T.deq(up[#up], { icon.spell.slot, icon.spell.bank }, "picked up from its book slot, as a drag would")
    -- Anywhere else X is still the window's own (Create).
    T.eq(entry("X", ns.List.lines[102]).label(), CREATE_PROFESSION or "Create")
    -- In a fight nothing can be picked up: no Bind.
    stub.EnterCombat()
    T.falsy(entry("X", icon) and entry("X", icon).label == (CONTEXT_ACTION_LABEL_BIND_TO_GAMEPAD_ACTION_BAR or DaylightUI.L["Bind"]))
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: only gathering professions: the list doesn't say you have none", function()
    local profs = PW.Sample()
    profs[1].craftingUI = false
    profs[3] = nil
    local ns = load({ profs = profs })
    ns.Window.Open(true)
    frame(20)
    T.falsy(page(ns).list.note:GetText() == DaylightUI.L["No professions yet."])
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: an Unlearn link at a primary profession's skill line, in red words, saying what it does", function()
    local ns = load()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    function tip:SetOwner(o) self.__owner = o end
    function tip:GetOwner() return self.__owner end
    function tip:IsOwned(o) return self.__owner == o end
    tip.__lines = {}
    function tip:AddLine(t) self.__lines[#self.__lines + 1] = t end
    local f = open(ns)
    T.truthy(f.drop:IsShown())
    T.eq(select(2, f.drop:GetPoint(1)), f.skill, "right after the skill bar")
    T.eq(f.drop.text:GetText(), "Unlearn", "says what it does, not a bare X")
    local bad = DaylightUI.Style.INK.BAD
    T.rgb({ f.drop.text:GetTextColor() }, bad, "red: it drops a profession")
    f.drop:GetScript("OnEnter")(f.drop)
    local all = table.concat(tip.__lines, " | ")
    T.truthy(all:find("Unlearn Tailoring", 1, true), all)
    T.truthy(all:find("learn it again", 1, true), "the tooltip says what it costs: " .. all)
    f.drop:GetScript("OnLeave")(f.drop)
    f.drop:Click()
    T.eq(stub.Asked(), "unlearn", "the box still asks")
    T.truthy(stub.AskText():find("Tailoring", 1, true))
    stub.Dismiss()
    f.tabs[2]:Click()
    frame(20)
    T.falsy(f.drop:IsShown(), "Cooking is secondary: no Unlearn")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the spells under the list say what they are", function()
    local ns = load()
    open(ns)
    frame(20)
    local row = ns.Spells.row
    T.eq(row.label:GetText(), "Abilities")
    local first = row.icons[1]
    T.truthy(first and first:IsShown(), "an icon shows")
    local _, _, _, x = first:GetPoint(1)
    T.truthy(x >= ns.Spells.Lead() and ns.Spells.Lead() > 0, "the icons start after the label")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: no What's Training, no link", function()
    local ns = load()
    open(ns)
    T.falsy(ns.Spells.row.training:IsShown())
end)

-- What's Training hangs its recipe tab on the game's window, which ours covers:
-- the spell row links to its floating window, on its profession view.
T.test("craft: with What's Training loaded, the link opens its recipe list", function()
    local opened, view = 0, nil
    local spec = PW.world()
    local ns
    stub.Load({ before = function()
        spec()
        stub.loadedAddOns.WhatsTraining = true
        SLASH_WHATSTRAINING1 = "/wt"
        SlashCmdList.WHATSTRAINING = function()
            opened = opened + 1
            local f = CreateFrame("Frame", "WhatsTrainingFloatingFrame", UIParent)
            function f.SetProfessionView(_, on) view = on end
            f:Show()
        end
    end })
    ns = stub.craft
    open(ns)
    local link = ns.Spells.row.training
    T.truthy(link:IsShown(), "the link shows")
    T.eq(link.text:GetText(), "What's Training")
    link:Click()
    T.eq(opened, 1, "its window opened once")
    T.eq(view, true, "on its recipe list")
    link:Click()
    T.eq(opened, 1, "already open: not toggled shut")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    SlashCmdList.WHATSTRAINING = nil
end)

T.test("craft: Unlearn still shows when the tabs crowd the header", function()
    local profs = PW.Sample()
    for i = 1, 12 do
        profs[#profs + 1] = { name = "Profession" .. i, skillLine = 900 + i, icon = 136249, spellID = 9000 + i, rank = 10, max = 75, recipes = {} }
    end
    local ns = load({ profs = profs })
    local f = open(ns)
    frame(20)
    T.truthy(f.drop:IsShown(), "unlearn stays reachable")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: six professions: the skill bar stops short of the tabs", function()
    local profs = PW.Sample()
    for i, name in ipairs({ "Leatherworking", "First Aid", "Fishing", "Poisons" }) do
        profs[#profs + 1] = { name = name, skillLine = 900 + i, icon = 136249, spellID = 9000 + i, rank = 10, max = 75, recipes = {} }
    end
    local ns = load({ profs = profs })
    local f = open(ns)
    T.truthy(#f.tabs >= 6, "a tab each")
    local tabs = 40
    for _, b in ipairs(f.tabs) do tabs = tabs + b:GetWidth() + DaylightUI.Win.TAB_GAP end
    local W = DaylightUI.Win
    local barEnd = W.EDGE + W.PORTRAIT + 12 + f.skillX + f.skill:GetWidth()
    T.truthy(f.skill:GetWidth() < ns.Window.BAR_W, "the bar gave up some width")
    T.truthy(not f.skill:IsShown() or barEnd + 10 <= f:GetWidth() - tabs, "bar ends " .. barEnd .. ", tabs start " .. (f:GetWidth() - tabs))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: ours in a fight: opens, switches tabs, our X closes the game's", function()
    local ns = load()
    PW.Load()
    frame(3)
    stub.EnterCombat()
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's stays parked")
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "ours opened in the fight")
    f.tabs[2]:Click()
    frame(20)
    T.eq(f.title:GetText(), "Cooking", "a tab works in the fight")
    f.close:Click()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f))
    T.falsy(ProfessionsFrame:IsShown(), "the trade skill closed, the game's frame with it")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(#PW.Calls("SetUIPanelAttribute"), 0, "the game's panel layout left alone, in the fight and after")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: motion off, everything still opens", function()
    stub.Load({ before = function()
        PW.world({})()
        DaylightUIDB.profileData["DPS/Tank"].general = { motion = false }
    end })
    local ns = stub.craft
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.eq(f:GetAlpha(), 1)
end)

T.test("craft: someone's linked recipes open the small window; your own profession after takes over", function()
    local ns = load()
    PW.Load()
    frame(3)
    PW.state.linked, PW.state.linkedName, PW.state.linkedSkill = true, "Barry Maannalaow", 81
    PW.Open(197)
    frame(10)
    local view = ns.View.frame
    T.truthy(view and DaylightUI.Win.IsOpen(view), "the small window opens")
    T.truthy(view:GetWidth() < ns.Window.W / 2 + 1, "smaller than your own")
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "yours stays shut")
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's window stays parked")
    T.eq(view.title:GetText(), "Tailoring")
    T.truthy(string.find(view.sub:GetText(), "Barry Maannalaow", 1, true), "whose it is")
    T.truthy(string.find(view.sub:GetText(), "81", 1, true), "their skill, not yours")
    T.truthy(next(ns.View.lines) ~= nil, "their recipes")
    PW.state.linked = false
    PW.state.linkedSkill = nil
    PW.Open(185)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(view), "the small window goes")
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame), "yours opens")
    T.eq(ns.Window.frame.title:GetText(), "Cooking")
    T.truthy(ProfessionsFrame:IsShown())
    T.eq(#PW.Calls("CloseTradeSkill"), 0, "the trade skill never closed")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's frame shows on TRADE_SKILL_SHOW and someone's list comes after it. The
-- game itself waits for that (ProfessionsMixin:OnEvent, IsDataSourceChanging).
T.test("craft: a link whose list comes in after the frame shows still opens the small window", function()
    local ns = load()
    PW.Load()
    frame(3)
    PW.LinkOpens(true)
    frame(5)
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "waiting, not given to the game")
    PW.LinkArrives(197, "Brat Mage")
    frame(10)
    T.truthy(ns.View.frame and DaylightUI.Win.IsOpen(ns.View.frame), "the small window opens")
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's stays parked")
    T.eq(ns.View.frame.title:GetText(), "Tailoring")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: a link that looked like nothing at first is taken back from the game", function()
    local ns = load()
    PW.Load()
    frame(3)
    PW.LinkOpens(false)
    frame(5)
    PW.LinkArrives(197, "Brat Mage")
    frame(10)
    T.truthy(ns.View.frame and DaylightUI.Win.IsOpen(ns.View.frame), "the small window opens")
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "taken back")
    T.truthy(ProfessionsFrame:IsShown(), "still open underneath")
    T.eq(#PW.Calls("CloseTradeSkill"), 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the small window offers nothing to make, and its X closes the game's window too", function()
    local ns = load()
    PW.Load()
    frame(3)
    PW.state.linked, PW.state.linkedName = true, "Barry"
    PW.Open(197)
    frame(10)
    T.falsy(ns.View.page.make, "no Create button")
    ns.View.frame.onClose()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(ns.View.frame))
    T.falsy(ProfessionsFrame:IsShown(), "the trade skill's window goes with it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: a link clicked with your own window open swaps to the small window", function()
    local ns = load()
    PW.Load()
    frame(3)
    PW.Open(185)
    frame(10)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
    PW.state.linked, PW.state.linkedName = true, "Barry"
    PW.Open(197)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "yours goes")
    T.truthy(DaylightUI.Win.IsOpen(ns.View.frame), "theirs opens")
    T.eq(ns.View.frame.title:GetText(), "Tailoring")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Links clicked with a window already up: the list still comes in after
-- TRADE_SKILL_SHOW, and while it does the game may still answer with what was open
-- before (stale) or with nothing.
for _, stale in ipairs({ false, true }) do
    local how = stale and " (old profession still read)" or ""
    T.test("craft: a slow link clicked with your own window open opens the small window" .. how, function()
        local ns = load()
        PW.Load()
        frame(3)
        PW.Open(185)
        frame(10)
        T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
        PW.LinkOpens(true, stale)
        frame(5)
        PW.LinkArrives(197, "Brat Mage")
        frame(20)
        T.truthy(ns.View.frame and DaylightUI.Win.IsOpen(ns.View.frame), "theirs opens")
        T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "yours goes")
        T.eq(ns.View.frame.title:GetText(), "Tailoring")
        T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's stays parked")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)

    T.test("craft: a second slow link replaces the first in the small window" .. how, function()
        local ns = load()
        PW.Load()
        frame(3)
        PW.LinkOpens(true)
        frame(5)
        PW.LinkArrives(197, "Brat Mage")
        frame(20)
        T.truthy(ns.View.frame and DaylightUI.Win.IsOpen(ns.View.frame))
        PW.LinkOpens(true, stale)
        frame(5)
        PW.LinkArrives(185, "Barry")
        frame(20)
        T.truthy(DaylightUI.Win.IsOpen(ns.View.frame), "still the small window")
        T.eq(ns.View.frame.title:GetText(), "Cooking")
        T.truthy(string.find(ns.View.frame.sub:GetText() or "", "Barry", 1, true), "the new owner")
        T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "never yours")
        T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's stays parked")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)

    T.test("craft: a link clicked with nothing open, read stale at first, opens the small window" .. how, function()
        local ns = load()
        PW.Load()
        frame(3)
        PW.Open(185)
        frame(10)
        PW.Close()
        frame(20)
        PW.LinkOpens(false, stale)
        frame(5)
        PW.LinkArrives(197, "Brat Mage")
        frame(20)
        T.truthy(ns.View.frame and DaylightUI.Win.IsOpen(ns.View.frame), "theirs opens")
        T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "not yours")
        T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's stays parked")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("craft: a guild member's recipes are the small window; the whole guild's list stays the game's", function()
    local ns = load()
    PW.Load()
    frame(3)
    PW.state.guildMember = true
    PW.Open(197)
    frame(10)
    T.truthy(DaylightUI.Win.IsOpen(ns.View.frame), "one member's")
    PW.Close()
    frame(10)
    PW.state.guildMember, PW.state.guild = false, true
    PW.Open(197)
    frame(10)
    T.falsy(ns.View.frame and DaylightUI.Win.IsOpen(ns.View.frame), "the guild's")
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    T.eq(ProfessionsFrame:GetParent(), UIParent, "its crafters list is the game's")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the Slot chip shows one slot at a time through the game's filter; another profession starts on all", function()
    local ns = load()
    local f = open(ns)
    local list = page(ns).list
    T.truthy(list.slot:IsShown(), "Tailoring makes gear")
    ns.List.PickSlot(2)
    frame(3)
    T.eq(names(ns), "Brown Linen Shirt", "Chest only")
    T.eq(list.slot.text:GetText(), "Chest")
    T.truthy(list.slot.on, "lit while it filters")
    local last = PW.Calls("SetInventorySlotFilter")
    T.deq(last[#last], { 2, true, true }, "the game's one-slot filter")
    ns.List.PickSlot(3)
    frame(3)
    T.eq(names(ns), "Bolt of Silk Cloth, Bolt of Linen Cloth", "Created Items: what isn't gear")
    ns.List.PickSlot(nil)
    frame(3)
    T.eq(names(ns), "Bolt of Silk Cloth, Bolt of Linen Cloth, Azure Silk Hood, Brown Linen Shirt")
    T.eq(list.slot.text:GetText(), "Slot")
    ns.List.PickSlot(1)
    f.tabs[2]:Click()
    frame(20)
    T.falsy(list.slot:IsShown(), "Cooking has no slots")
    T.isnil(ns.List.slot, "the filter's gone")
    T.truthy(#PW.Calls("ClearInventorySlotFilter") >= 2)
    T.eq(names(ns), "Charred Wolf Meat")
end)

-- ---------------------------------------------------------------------
-- Making things (Make.lua)
-- ---------------------------------------------------------------------

local function footer(ns) return ns.Make.foot end

T.test("craft: the footer: Create, the amount, Create all [n]", function()
    local ns = load()
    open(ns)
    local foot = footer(ns)
    T.eq(foot.buttons[1].text:GetText(), CREATE_PROFESSION or "Create")
    T.falsy(foot.buttons[1].off, "2 bolts of silk can be made")
    T.eq(foot.buttons[2].text:GetText(), "Create all [2]")
    T.truthy(ns.Make.box:IsShown())
    T.eq(ns.Make.box.num:GetText(), "1")
    ns.Make.box.more:Click()
    ns.Make.box.more:Click()
    T.eq(ns.Make.amount, 2, "never more than you can make")
    T.truthy(ns.Make.box.more.off)
    ns.List.lines[104]:Click()
    frame(5)
    T.eq(ns.Make.amount, 1, "a new recipe starts at one")
    T.truthy(foot.buttons[1].off, "nothing to make it with")
    T.truthy(foot.buttons[2].off)
end)

-- The game's crafting page (ValidateControls) lets Create through when
-- HasNoReagentCost says so, whatever is in the bags, and offers no Create all then.
T.test("craft: a recipe that costs no materials can be made with none in the bags", function()
    local profs = PW.Sample()
    for _, r in ipairs(profs[1].recipes) do if r.id == 104 then r.free = true end end
    local ns = load({ profs = profs })
    open(ns)
    ns.List.lines[104]:Click()
    frame(5)
    local foot = footer(ns)
    T.falsy(foot.buttons[1].off, "Create is on with no linen in the bags")
    T.falsy(foot.buttons[2] and foot.buttons[2]:IsShown(), "no Create all, as the game's page")
    T.falsy(ns.Make.box:IsShown(), "no amount either")
    local right = page(ns).recipe.stack
    T.truthy(shown(right, "lineSpec")[1].value:GetText() ~= "Missing materials", "not called missing")
    page(ns).list.mats:Click()
    T.truthy(names(ns):find("Bolt of Linen Cloth", 1, true), "Have materials keeps it")
    page(ns).list.mats:Click()
    ns.List.lines[104]:Click()
    frame(5)
    foot.buttons[1]:Click()
    local calls = PW.Calls("CraftRecipe")
    T.eq(#calls, 1, "Create crafts it")
    T.eq(calls[1][1], 104)
    T.eq(calls[1][2], 1)
end)

-- What the client hands an edit box's OnTextChanged when the player types.
local function typeInto(box, text)
    box.__text = text
    box:GetScript("OnTextChanged")(box, true)
end

T.test("craft: typing the amount past what you can make shows the most", function()
    local ns = load()
    open(ns)
    local num = ns.Make.box.num
    typeInto(num, "5555")
    T.eq(ns.Make.amount, 2)
    T.eq(num:GetText(), "2", "the box never holds a number it won't make")
    typeInto(num, "")
    T.eq(num:GetText(), "", "an emptied box stays empty while typing")
end)

-- The client deletes the selection on a full box but drops the key that
-- replaced it: Ctrl+A over "5555" (four letters, the box's limit) then "56" left
-- only "6". The box keeps a letter to spare, and the limit is kept in Lua.
T.test("craft: a full amount box takes a key typed over its selection", function()
    local W = DaylightUI.Widgets
    local box = W.Input(UIParent, { numeric = true, maxLetters = 4 })
    box:SetText("5555")
    typeInto(box, "5")
    T.eq(box:GetText(), "5", "typed over the whole selection")
    typeInto(box, "56")
    T.eq(box:GetText(), "56")
    box:SetText("5555")
    typeInto(box, "55556")
    T.eq(box:GetText(), "5555", "a key on a full box is still refused")
    box:SetText("")
    typeInto(box, "12345")
    T.eq(box:GetText(), "1234", "a long paste is cut to fit")
end)

T.test("craft: on a controller, as the game's crafting footer: X makes the amount, X held makes all, Y shares, the menu buttons filter and search", function()
    local ns = load()
    local f = open(ns)
    local function entry(key, at)
        for _, e in ipairs(f.padKeys) do
            if e.key == key and (not e.when or e.when(at)) then return e end
        end
    end
    local x = entry("X")
    T.eq(x.label(), CREATE_PROFESSION or "Create")
    T.eq(x.hold.label(), "Create all [2]")
    x.hold.run()
    T.deq(PW.Calls("CraftRecipe")[1], { 102, 2 })
    T.isnil(entry("X"), "nothing more while it's making")
    -- Y on a recipe is the right-click menu: favorite, track and share.
    local row = ns.List.lines[102]
    local Pad, Widgets = DaylightUI.Pad, DaylightUI.Widgets
    local wasOn = Pad.On
    Pad.On = function() return true end
    local more
    for _, e in ipairs(Pad.Entries(f)) do
        if e.key == "Y" and (not e.when or e.when(row)) then more = e break end
    end
    T.truthy(more, "a recipe's more actions")
    more.run(row)
    local texts = {}
    for n = 1, 10 do local r = Widgets.MenuRow(n); if r and r:IsVisible() then texts[#texts + 1] = r.text:GetText() end end
    T.eq(table.concat(texts, ", "), table.concat({ BATTLE_PET_FAVORITE or "Set Favorite",
        PROFESSIONS_TRACK_RECIPE or "Track Recipe", SOCIAL_SHARE_TEXT or "Share" }, ", "))
    Widgets.CloseMenu()
    Pad.On = wasOn
    for _, e in ipairs(Pad.Entries(f)) do
        if e.key == "Y" then T.falsy(not e.when or e.when(nil), "not off a recipe") end
    end
    local box, focused = ns.List.pane.search, false
    box.SetFocus = function() focused = true end   -- the fake game keeps no focus
    entry("MENU_LEFT", nil).run()
    T.truthy(focused, "the search box")
    T.isnil(entry("MENU_LEFT", ns.List.pane.search), "not while on it")
end)

T.test("craft: Create makes the amount; the footer shows the progress, then comes back", function()
    local ns = load()
    open(ns)
    ns.Make.SetAmount(2)
    footer(ns).buttons[1]:Click()
    T.deq(PW.Calls("CraftRecipe")[1], { 102, 2 })
    local row = ns.Make.row
    T.truthy(row:IsShown(), "the progress row")
    T.falsy(footer(ns).frame:IsShown())
    T.truthy(stub.Text(row.text):find("1", 1, true))
    PW.Cast()
    frame(2)
    T.truthy(row:IsShown(), "one to go")
    T.truthy(stub.Text(row.text):find("2", 1, true), stub.Text(row.text))
    PW.Cast()
    frame(5)
    T.falsy(row:IsShown(), "done")
    T.truthy(footer(ns).frame:IsShown())
    T.eq(ns.List.lines[102].value:GetText(), "", "the silk is used up")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- In game, hiding the footer before the call blocked the craft.
T.test("craft: the craft starts while the pressed button is still there", function()
    for _, i in ipairs({ 1, 2 }) do
        local ns = load()
        open(ns)
        PW.Press(footer(ns).buttons[i])
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        T.truthy(ns.Make.row:IsShown(), "the progress row comes after it")
    end
end)

T.test("craft: Create all makes every one; a failed cast ends it", function()
    local ns = load()
    open(ns)
    footer(ns).buttons[2]:Click()
    T.deq(PW.Calls("CraftRecipe")[1], { 102, 2 })
    PW.Cast(false)
    frame(3)
    T.falsy(ns.Make.row:IsShown(), "back to the footer")
    T.falsy(ns.Make.Busy())
end)

-- One cast of the craft under way at times of the test's own, in seconds.
local function castFrom(id, from, to, ok)
    PW.state.castInfo = { name = "Craft", from = from * 1000, to = to * 1000 }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-x", id)
    PW.state.castInfo = nil
    if ok then stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-x", id) end
end

-- The time left as read, without its color codes.
local function shownTime(row)
    return (row.time:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

T.test("craft: the progress row says how long the rest will take", function()
    local ns = load()
    open(ns)
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    local row = ns.Make.row
    castFrom(102, 1000, 1003)
    T.truthy(row.time:IsShown())
    T.eq(shownTime(row), "0:06 left", "this cast's 3 s and one more like it")
    stub.Advance(1)
    stub.RunOnUpdate(row, 1)
    T.eq(shownTime(row), "0:05 left", "counts down with the cast")
    stub.SetTime(nil, 1003)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-x", 102)
    stub.SetTime(nil, 1003.5)
    castFrom(102, 1003.5, 1006.5)
    T.eq(shownTime(row), "0:03 left", "the last one: its own cast")
end)

T.test("craft: the time left counts the pause between casts once it's seen one", function()
    local profs = PW.Sample()
    local ns = load({ profs = profs })
    open(ns)
    stub.SetTime(nil, 1000)
    ns.Make.Start(ns.Make.recipe, 4)
    local row = ns.Make.row
    castFrom(102, 1000, 1002, true)
    stub.SetTime(nil, 1003)
    castFrom(102, 1003, 1005)
    T.eq(shownTime(row), "0:08 left", "2 s left of this one, then two more 3 s apart")
end)

T.test("craft: a run's own pace counts down the next run from its first cast", function()
    local ns = load()
    open(ns)
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    castFrom(102, 1000, 1003, true)
    stub.SetTime(nil, 1003.5)
    castFrom(102, 1003.5, 1006.5, true)
    frame(3)
    T.falsy(ns.Make.Busy(), "done")
    stub.SetTime(nil, 1100)
    footer(ns).buttons[2]:Click()
    castFrom(102, 1100, 1103)
    T.eq(shownTime(ns.Make.row), "0:07 left", "3 s of this cast, then one more 3.5 s apart")
end)

-- How far in from the Stop button the bar ends, px (12 is the full width).
local function barIn(row)
    for i = 1, 2 do
        local p, rel, _, x = row.bar:GetPoint(i)
        if p == "RIGHT" then T.eq(rel, row.stop); return -x end
    end
end

T.test("craft: the bar keeps the full width until a time shows, then eases aside for it", function()
    local ns = load()
    open(ns)
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    local row = ns.Make.row
    frame(10)
    T.eq(barIn(row), 12, "no time yet: the bar runs to Stop")
    castFrom(102, 1000, 1003)
    local room = row.time:GetStringWidth() + 8
    T.eq(barIn(row), 12, "the move starts where the bar was")
    frame(2)
    local mid = barIn(row)
    T.truthy(mid > 12 and mid < 12 + room, "on its way: " .. mid)
    frame(10)
    T.eq(barIn(row), 12 + room, "settled beside the time")
    -- The next run starts full width again.
    ns.Make.Finish()
    stub.SetTime(nil, 1100)
    footer(ns).buttons[2]:Click()
    T.eq(barIn(ns.Make.row), 12)
    T.falsy(ns.Make.row.time:IsShown())
end)

T.test("craft: the time left fades in with Motion", function()
    local ns = load()
    open(ns)
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    local row = ns.Make.row
    castFrom(102, 1000, 1003)
    T.truthy(row.time:IsShown())
    T.eq(row.time:GetAlpha(), 0, "starts clear")
    frame(2)
    T.truthy(row.time:GetAlpha() > 0 and row.time:GetAlpha() < 1, "fading in")
    frame(10)
    T.eq(row.time:GetAlpha(), 1)
end)

T.test("craft: the time's room is sized from its text, so a longer language fits", function()
    local ns = load()
    open(ns)
    DaylightUI.L["%s left"] = "Осталось: %s"
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    local row = ns.Make.row
    castFrom(102, 1000, 1003)
    frame(12)
    T.eq(shownTime(row), "Осталось: 0:06")
    T.eq(barIn(row), 12 + row.time:GetStringWidth() + 8, "room for all of it")
end)

T.test("craft: the room only grows during a run, so the bar holds still as the minutes drop", function()
    local profs = PW.Sample()
    local ns = load({ profs = profs })
    open(ns)
    stub.SetTime(nil, 1000)
    ns.Make.Start(ns.Make.recipe, 200)
    local row = ns.Make.row
    castFrom(102, 1000, 1003)
    frame(12)
    T.eq(shownTime(row), "10:00 left")
    local wide = barIn(row)
    stub.Advance(1)
    stub.RunOnUpdate(row, 1)
    frame(12)
    T.eq(shownTime(row), "9:59 left")
    T.eq(barIn(row), wide, "kept the room of the longer text")
end)

T.test("craft: a long pause between casts is left out of the pace", function()
    local profs = PW.Sample()
    local ns = load({ profs = profs })
    open(ns)
    stub.SetTime(nil, 1000)
    ns.Make.Start(ns.Make.recipe, 4)
    local row = ns.Make.row
    castFrom(102, 1000, 1002, true)
    stub.SetTime(nil, 1003)
    castFrom(102, 1003, 1005, true)
    -- A prompt left open for a minute before the next cast.
    stub.SetTime(nil, 1063)
    castFrom(102, 1063, 1065)
    T.eq(shownTime(row), "0:05 left", "2 s of this one, then one more 3 s on: the minute doesn't count")
    T.eq(ns.Make.periods[102], 3)
end)

T.test("craft: the time itself is in the accent, the rest of the line in the plain ink", function()
    local ns = load()
    open(ns)
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    local row = ns.Make.row
    castFrom(102, 1000, 1003)
    local pop = DaylightUI.Win.Parts.Hex({ DaylightUI.Style.Pop() })
    T.eq(row.time:GetText(), pop .. "0:06|r left")
end)

T.test("craft: a translation with the time at its end keeps only the time in the accent", function()
    local ns = load()
    open(ns)
    DaylightUI.L["%s left"] = "Осталось: %s"
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    castFrom(102, 1000, 1003)
    local pop = DaylightUI.Win.Parts.Hex({ DaylightUI.Style.Pop() })
    T.eq(ns.Make.row.time:GetText(), "Осталось: " .. pop .. "0:06|r")
end)

T.test("craft: the time's text is built only when the whole second changes", function()
    local ns = load()
    open(ns)
    stub.SetTime(nil, 1000)
    footer(ns).buttons[2]:Click()
    local row = ns.Make.row
    castFrom(102, 1000, 1003)
    local formats, real = 0, string.format
    string.format = function(f, ...)
        if f == DaylightUI.L["%s left"] then formats = formats + 1 end
        return real(f, ...)
    end
    local sets = 0
    local set = row.time.SetText
    row.time.SetText = function(self, ...) sets = sets + 1; return set(self, ...) end
    for _ = 1, 9 do
        stub.Advance(0.1)
        stub.RunOnUpdate(row, 0.1)
    end
    local within = formats
    stub.Advance(0.2)
    stub.RunOnUpdate(row, 0.2)
    string.format = real
    row.time.SetText = set
    T.eq(within, 0, "nothing built within the same second")
    T.eq(formats, 1, "built once the second changed")
    T.eq(sets, 1)
    T.eq(shownTime(row), "0:05 left")
end)

T.test("craft: Stop is the secure /stopcasting over our button, out of combat", function()
    local ns = load()
    open(ns)
    footer(ns).buttons[1]:Click()
    local stop = ns.Make.row.stop
    stop.GetLeft = function() return 600 end
    stop.GetBottom = function() return 100 end
    stop:GetScript("OnEnter")(stop)
    local b = ns.Make.caster.button
    T.truthy(b and b:IsShown())
    T.eq(b:GetParent(), UIParent, "never the window's child")
    T.eq(b:GetAttribute("type1"), "macro")
    T.eq(b:GetAttribute("macrotext1"), "/stopcasting")
    stub.FireEvent("UPDATE_TRADESKILL_CAST_STOPPED", false)
    frame(3)
    T.falsy(ns.Make.row:IsShown(), "stopped: the footer again")
end)

T.test("craft: an enchant is made once, with no amount", function()
    local profs = PW.Sample()
    profs[1].recipes[2].enchant = true
    local ns = load({ profs = profs })
    open(ns)
    T.falsy(ns.Make.box:IsShown())
    T.falsy(footer(ns).buttons[2] and footer(ns).buttons[2]:IsShown(), "no Create all")
    footer(ns).buttons[1]:Click()
    T.eq(PW.Calls("CraftEnchant")[1][1], 102)
    T.eq(PW.Calls("CraftEnchant")[1][2], 1)
    T.truthy(ns.Make.row:IsShown(), "waiting for the item to enchant")
    -- The item never picked (right-click, Escape): the game says the cast was
    -- canceled and no cast event ever comes.
    stub.FireEvent("CURRENT_SPELL_CAST_CHANGED", true)
    frame(3)
    T.falsy(ns.Make.row:IsShown(), "canceled: the footer again, not stuck on Making 1 of 1")
    T.falsy(ns.Make.Busy())
end)

local function enchanter(items)
    local profs = PW.Sample()
    profs[1].recipes[2].enchant = true
    local ns = load({ profs = profs })
    PW.EnchantItems(items)
    PW.SetBag(4306, 20)
    open(ns)
    return ns
end

T.test("craft: an enchant lists what it can go on, and with nothing picked still asks for the click", function()
    local bracers = { guid = "Item-1", name = "Worn Bracers" }
    local ns = enchanter({ bracers })
    T.truthy(page(ns).recipe.target, "asks for an item")
    T.falsy(ns.Make.box:IsShown(), "no amount yet")
    footer(ns).buttons[1]:Click()
    T.eq(PW.Calls("CraftEnchant")[1][3], nil, "no item: the game's own click")
end)

T.test("craft: an enchant the game lists no item for stays as it was", function()
    local ns = enchanter({})
    T.falsy(page(ns).recipe.target)
end)

T.test("craft: a picked item is enchanted with no click, and remembered", function()
    local bracers = { guid = "Item-1", name = "Worn Bracers" }
    local ns = enchanter({ bracers })
    ns.Make.SetTarget("Item-1")
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    footer(ns).buttons[1]:Click()
    local c = PW.Calls("CraftEnchant")[1]
    T.eq(c[2], 1)
    T.eq(c[3], bracers)
    T.truthy(ns.Make.row:IsShown())
    PW.Cast()
    frame(3)
    T.falsy(ns.Make.Busy(), "done")
    T.eq(DaylightUI.DB.Character().craftTargets[1], "Item-1")
end)

-- A player's report: Enchant all [29] on a pair of bracers made one, then sat on
-- "Making 2 of 29" and gave up. The game's own window has no Enchant All or amount for
-- gear, only for an item that stacks.
T.test("craft: gear takes one enchant a press, so a run never sits waiting for a second", function()
    local ns = enchanter({ { guid = "Item-1", name = "Worn Bracers" } })
    ns.Make.SetTarget("Item-1")
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    T.truthy(ns.Make.recipe.count > 2, "materials for several")
    T.falsy(ns.Make.box:IsShown(), "no amount for gear")
    T.falsy(footer(ns).buttons[2] and footer(ns).buttons[2]:IsShown(), "no Enchant all for gear")
    ns.Make.CreateAll()
    T.eq(#PW.Calls("CraftEnchant"), 0, "nor from a controller's held button")
    ns.Make.SetAmount(5)
    footer(ns).buttons[1]:Click()
    T.eq(PW.Calls("CraftEnchant")[1][2], 1, "one cast asked for")
    PW.Cast()
    frame(3)
    T.falsy(ns.Make.Busy(), "made: nothing left to wait for")
    T.falsy(ns.Make.row:IsShown(), "the footer is back at once")
    -- The next press is the next enchant, still with no click on the item.
    footer(ns).buttons[1]:Click()
    T.eq(#PW.Calls("CraftEnchant"), 2)
    T.eq(#PW.Calls("ReplaceTradeskillEnchant"), 1, "over the one just laid: answered for you")
    PW.Cast()
    frame(3)
    T.falsy(ns.Make.Busy())
end)

T.test("craft: an item that stacks takes an amount and Enchant all", function()
    local scroll = { guid = "Item-2", name = "Blank Scroll", stacks = 20 }
    local ns = enchanter({ scroll })
    ns.Make.SetTarget("Item-2")
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    T.truthy(ns.Make.box:IsShown(), "the amount")
    T.truthy(footer(ns).buttons[2]:IsShown(), "Enchant all")
    ns.Make.SetAmount(2)
    footer(ns).buttons[1]:Click()
    local c = PW.Calls("CraftEnchant")[1]
    T.eq(c[2], 2)
    T.eq(c[3], scroll)
    PW.Cast()
    T.truthy(ns.Make.Busy(), "one to go")
    PW.Cast()
    frame(3)
    T.falsy(ns.Make.Busy(), "both done")
end)

T.test("craft: the game's replace question stays for someone else's enchant, then yours is answered", function()
    local bracers = { guid = "Item-1", name = "Worn Bracers", enchant = "Enchant Bracer - Stamina" }
    local ns = enchanter({ bracers })
    ns.Make.SetTarget("Item-1")
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    footer(ns).buttons[1]:Click()
    T.eq(#PW.Calls("ReplaceTradeskillEnchant"), 0, "the first answer is the player's")
    frame(3)
    T.falsy(ns.Make.row:IsShown(), "the footer steps aside: No tells nobody")
    -- Yes: the game's button.
    C_Item.ReplaceTradeskillEnchant()
    PW.Cast()
    frame(3)
    T.falsy(ns.Make.Busy(), "made")
    footer(ns).buttons[1]:Click()
    T.eq(#PW.Calls("ReplaceTradeskillEnchant"), 2, "the same enchant again: answered for you")
    T.eq(PW.Calls("StaticPopup_Hide")[1][1], "REPLACE_TRADESKILL_ENCHANT")
    PW.Cast()
    frame(3)
    T.falsy(ns.Make.Busy())
end)

T.test("craft: a picked item can be cleared, back to the game's click", function()
    local ns = enchanter({ { guid = "Item-1", name = "Worn Bracers" } })
    ns.Make.SetTarget("Item-1")
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    T.truthy(ns.Make.TargetFor(ns.Make.recipe), "picked")
    ns.Make.ClearTarget(ns.Make.recipe)
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    T.falsy(ns.Make.TargetFor(ns.Make.recipe), "cleared")
    T.falsy(ns.Make.box:IsShown(), "one at a time again")
    footer(ns).buttons[1]:Click()
    local c = PW.Calls("CraftEnchant")[1]
    T.eq(c[2], 1)
    T.eq(c[3], nil, "no item: the game's click, on anything, a trade's item too")
end)

T.test("craft: a run the game stops short gives the footer back", function()
    local ns = enchanter({ { guid = "Item-1", name = "Blank Scroll", stacks = 20 } })
    ns.Make.SetTarget("Item-1")
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    ns.Make.SetAmount(2)
    footer(ns).buttons[1]:Click()
    PW.Cast()
    T.truthy(ns.Make.Busy())
    stub.Advance(ns.Make.GAP + 0.1)
    frame(3)
    T.falsy(ns.Make.Busy())
end)

T.test("craft: another spell canceled before a craft's first cast leaves its progress row", function()
    local ns = load()
    open(ns)
    footer(ns).buttons[2]:Click()
    -- A targeting spell canceled (right-click) before the craft's cast started.
    -- Only an enchant waits on a pick like that.
    stub.FireEvent("CURRENT_SPELL_CAST_CHANGED", true)
    frame(3)
    T.truthy(ns.Make.row:IsShown(), "still making")
    T.truthy(ns.Make.Busy())
    PW.Cast(); PW.Cast()
    frame(3)
    T.falsy(ns.Make.row:IsShown(), "both made: the footer again")
end)

T.test("craft: a skill point: the bar glides, +1 floats up, a recipe's color eases to its next", function()
    local ns = load()
    local f = open(ns)
    local before = { ns.List.lines[101].name:GetTextColor() }
    PW.state.profs[1].recipes[1].difficulty = 1   -- the hood, orange to yellow
    PW.SkillUp()
    frame(2)
    T.eq(f.plus:GetText(), "+1")
    T.truthy(f.plus:GetAlpha() > 0, "floating")
    T.rgb({ f.plus:GetTextColor() }, DaylightUI.Style.INK.GOOD)
    local mid = { ns.List.lines[101].name:GetTextColor() }
    T.truthy(mid[2] ~= before[2] or mid[1] ~= before[1], "on its way")
    frame(60)
    T.rgb({ ns.List.lines[101].name:GetTextColor() }, ns.Data.Color(1), "yellow now")
    T.eq(f.plus:GetAlpha(), 0, "gone")
    local _, hi = f.skill:GetMinMaxValues()
    T.near(f.skill:GetValue(), 149, 0.01)
end)

T.test("craft: every profession's spells under the list, dragged to a bar", function()
    local ns = load()
    open(ns)
    local icons = {}
    for _, b in ipairs(ns.Spells.row.icons) do if b:IsShown() then icons[#icons + 1] = b end end
    T.truthy(ns.Spells.row:IsShown())
    T.eq(#icons, 4, "Tailoring, Herbalism, Find Herbs, Cooking (the passive left out)")
    T.eq(icons[3].spell.name, "Find Herbs")
    T.eq(icons[3].icon:GetTexture(), 133939)
    icons[3]:GetScript("OnDragStart")(icons[3])
    T.eq(PW.Calls("PickupSpellBookItem")[1][1], 22, "its spellbook slot")
    T.eq(#ns.Spells.Pieces(), 4, "they lift in with the list")
end)

T.test("craft: the corner grip resizes the window: the list a share wider, the recipe the rest", function()
    local ns = load()
    ns.Window.SaveSpot(600, 700)
    local f = open(ns)
    local W = ns.Window
    local p = page(ns)
    T.near(p.list:GetWidth(), ns.List.W, 0.5, "the list its own width at first")
    local filled, fill = 0, ns.Recipe.Fill
    ns.Recipe.Fill = function(...) filled = filled + 1; return fill(...) end
    -- The grip's own resize, as a drag 200 px right ends.
    local grip = f.grip
    f.GetLeft = function(self) local _, _, _, x = self:GetPoint(1); return x end
    f.GetTop = function(self) return select(5, self:GetPoint(1)) end
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 100, 700)
    local e = f:GetEffectiveScale()
    stub.cursorPos = { (100 + W.W) * e, (700 - W.H) * e }
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    stub.cursorPos = { (100 + W.W + 200) * e, (700 - W.H) * e }
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    T.near(f:GetWidth(), W.W + 200, 0.5, "200 wider")
    T.near(p.list:GetWidth(), ns.List.W + math.floor(200 * W.LIST_SHARE), 0.5, "the list takes its share")
    T.truthy(filled > 0, "the recipe laid out again (the fake game has no layout to measure)")
    T.near(ns.module.db.sizes.all[1], W.W + 200, 0.5, "saved")
    ns.Recipe.Fill = fill
end)

-- DaylightMogul (the same author's AH addon) has a profession window of its own.
-- While its API 1.3 says Craft.Owns(), Daylight UI's steps aside (not built, no
-- key), the Skins leave the game's frame alone (Mogul parks it), and the options
-- page says so. With Mogul absent, older or broken, everything works as before.
local function mogul(version, owns)
    return { API = { version = version, Craft = { Owns = owns } } }
end

-- The chat around a share. The game's InsertLink only returns true when a box (or a
-- macro) took the link.
local function fakeChat(boxOpen)
    local chat = { inserted = {}, sent = {} }
    local was = { _G.ChatFrameUtil, _G.C_ChatInfo, _G.GetChannelList, _G.IsInGuild }
    _G.ChatFrameUtil = { InsertLink = function(link)
        if not boxOpen then return false end
        chat.inserted[#chat.inserted + 1] = link
        return true
    end }
    _G.C_ChatInfo = { SendChatMessage = function(msg, kind, _, target)
        chat.sent[#chat.sent + 1] = { msg, kind, target }
    end, InChatMessagingLockdown = function() return chat.locked == true end }
    _G.GetChannelList = function() return 1, "General", false, 2, "Trade", true, 5, "Crafters", false end
    _G.IsInGuild = function() return true end
    function chat.Done()
        _G.ChatFrameUtil, _G.C_ChatInfo, _G.GetChannelList, _G.IsInGuild = was[1], was[2], was[3], was[4]
        DaylightUI.Widgets.CloseMenu()
    end
    return chat
end

local function pickMenu(text)
    for _, r in ipairs(menuRows()) do
        if r.text and r.text:GetText() == text then r:Click(); return true end
    end
    return false
end

local function menuTexts()
    local out = {}
    for _, r in ipairs(menuRows()) do out[#out + 1] = r.text and r.text:GetText() or "" end
    return table.concat(out, ", ")
end

-- Shift-click on the profession's icon or name puts its link in the open chat box,
-- the way the game's own book does. A plain click only drags.
local function shiftClick(f, shift)
    local was = _G.IsModifiedClick
    _G.IsModifiedClick = function(k) return shift and k == "CHATLINK" end
    f.who:GetScript("OnClick")(f.who, "LeftButton")
    _G.IsModifiedClick = was
end

-- The game's modified clicks (IsModifiedClick with its Forever defaults from
-- Bindings_Camelot.xml, HandleModifiedItemClick from ItemButtonTemplate.lua),
-- with the keys held in `held` (SHIFT, CTRL).
local function gameClicks(held)
    local was = { _G.IsModifiedClick, _G.HandleModifiedItemClick }
    local keys = { CHATLINK = "SHIFT", DRESSUP = "CTRL", COMPAREITEMS = "SHIFT", RECIPEWATCHTOGGLE = "SHIFT" }
    local g = { dressed = {} }
    _G.IsModifiedClick = function(k)
        if k == nil then return held.SHIFT == true or held.CTRL == true end
        return held[keys[k] or ""] == true
    end
    _G.HandleModifiedItemClick = function(link)
        if not link then return false end
        if IsModifiedClick("CHATLINK") and ChatFrameUtil and ChatFrameUtil.InsertLink(link) then return true end
        if IsModifiedClick("DRESSUP") then g.dressed[#g.dressed + 1] = link; return true end
        return false
    end
    function g.Done() _G.IsModifiedClick, _G.HandleModifiedItemClick = was[1], was[2] end
    return g
end

T.test("craft: Shift-click on a recipe, an enchant too, puts the recipe's link in the open chat box", function()
    local profs = PW.Sample()
    profs[1].recipes[2].enchant = true
    local ns = load({ profs = profs })
    open(ns)
    local chat = fakeChat(true)
    local g = gameClicks({ SHIFT = true })
    for _, b in ipairs(shown(page(ns).list.stack, "lineSpec")) do
        local r = b.lineSpec.recipe
        if r and r.id == 102 then b.lineSpec.onClick(b) end
    end
    g.Done()
    chat.Done()
    T.truthy(chat.inserted[1] and chat.inserted[1]:find("Henchant:102", 1, true), "the enchant's link")
end)

-- The game's list (Blizzard_ProfessionsRecipeList.lua): a modified click goes to
-- HandleModifiedItemClick with the recipe's link; when nothing took it, Shift
-- (RECIPEWATCHTOGGLE) tracks or untracks the recipe. A modified click never picks.
T.test("craft: Shift-click with no chat box tracks the recipe, Ctrl-click tries it on, neither picks", function()
    local ns = load()
    open(ns)
    T.eq(ns.Window.Picked(), 102)
    local chat = fakeChat(false)
    local g = gameClicks({ SHIFT = true })
    ns.List.lines[101]:Click()
    g.Done()
    T.eq(ns.Window.Picked(), 102, "Shift-click didn't pick it")
    local calls = PW.Calls("SetRecipeTracked")
    T.eq(calls[1] and calls[1][1], 101, "tracked, the game's way")
    T.eq(calls[1] and calls[1][2], true)
    g = gameClicks({ CTRL = true })
    ns.List.lines[101]:Click()
    g.Done()
    chat.Done()
    T.eq(ns.Window.Picked(), 102, "Ctrl-click didn't pick it")
    T.truthy(g.dressed[1] and g.dressed[1]:find("Henchant:101", 1, true), "the recipe's link went to the game")
    T.eq(#PW.Calls("SetRecipeTracked"), 1, "Ctrl doesn't track")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's result icon (Blizzard_ProfessionsRecipeSchematicForm.lua) redraws its
-- tooltip every frame, so Shift compares the made item with what you wear, and its
-- click hands the made item's link to HandleModifiedItemClick (Shift links it,
-- Ctrl tries it on). A recipe result tooltip's data isn't an item's own in this
-- fake (a guess at why a player saw no compare): the compare must use the made item.
T.test("craft: Shift compares the made item on a recipe row and the recipe's result, pressed mid-hover too", function()
    local ns = load()
    open(ns)
    local shift, data, compared = false, nil, {}
    local shop = { shown = false }
    function shop:IsShown() return self.shown end
    function shop:Hide() self.shown = false end
    local was = { _G.GameTooltip, _G.GameTooltip_ShowCompareItem, _G.C_TooltipComparison, _G.TooltipUtil, _G.IsModifiedClick }
    local owner
    _G.GameTooltip = { shoppingTooltips = { shop },
        SetOwner = function(_, o) owner = o end, GetOwner = function() return owner end,
        IsOwned = function(_, o) return owner == o end, Show = function() end, Hide = function() owner = nil end,
        SetRecipeResultItem = function() data = { type = "recipe" } end,
        SetHyperlink = function(_, l) data = { type = "item", hyperlink = l } end,
        SetItemByID = function(_, id) data = { type = "item", hyperlink = "|Hitem:" .. id .. "|h" } end,
        GetPrimaryTooltipData = function() return data end }
    _G.C_TooltipComparison = { CompareItem = function(item)
        compared[#compared + 1] = item.hyperlink
        shop.shown = true
    end }
    -- The game's: only an item's own tooltip data has something to compare.
    _G.GameTooltip_ShowCompareItem = function(t)
        local d = t:GetPrimaryTooltipData()
        if d and d.type == "item" and d.hyperlink then C_TooltipComparison.CompareItem({ hyperlink = d.hyperlink }, t) end
    end
    _G.TooltipUtil = nil
    _G.IsModifiedClick = function(k) return shift and (k == "COMPAREITEMS" or k == nil) end
    local function hover(b, what)
        compared = {}
        shift = false
        b:GetScript("OnEnter")(b)
        T.eq(#compared, 0, what .. ": no compare without Shift")
        T.eq(type(b.UpdateTooltip), "function", what .. ": the game's tooltip timer has something to call")
        shift = true
        b:UpdateTooltip()
        T.truthy(compared[1] and compared[1]:find("Hitem:9101", 1, true), what .. ": Shift pressed mid-hover compares the hood")
        shift = false
        b:UpdateTooltip()
        T.falsy(shop.shown, what .. ": letting go of Shift takes it away")
        b:GetScript("OnLeave")(b)
    end
    hover(ns.List.lines[101], "a recipe row")
    ns.List.lines[101]:Click()
    frame(10)
    local top = shown(page(ns).recipe.stack, "lineSpec")[1]
    T.eq(top.lineSpec.recipe.id, 101)
    hover(top, "the recipe's result")
    _G.GameTooltip, _G.GameTooltip_ShowCompareItem, _G.C_TooltipComparison, _G.TooltipUtil, _G.IsModifiedClick =
        was[1], was[2], was[3], was[4], was[5]
    local g = gameClicks({ CTRL = true })
    top:Click()
    g.Done()
    T.truthy(g.dressed[1] and g.dressed[1]:find("Hitem:9101", 1, true), "Ctrl-click on the result tries the hood on")
    local chat = fakeChat(true)
    g = gameClicks({ SHIFT = true })
    top:Click()
    g.Done()
    chat.Done()
    T.truthy(chat.inserted[1] and chat.inserted[1]:find("Hitem:9101", 1, true), "Shift-click links the made item")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: Shift-click on the profession's name puts its link in the open chat box", function()
    local ns = load()
    local f = open(ns)
    T.falsy(f.share, "no share icon in the header")
    local chat = fakeChat(true)
    shiftClick(f, false)
    T.eq(#chat.inserted, 0, "a plain click links nothing")
    shiftClick(f, true)
    T.truthy(chat.inserted[1] and chat.inserted[1]:find("[Tailoring]", 1, true))
    T.eq(#chat.sent, 0)
    T.eq(#menuRows(), 0)
    chat.Done()
end)

T.test("craft: Shift-click with no chat box open posts nothing and asks nothing", function()
    local ns = load()
    local f = open(ns)
    local chat = fakeChat(false)
    shiftClick(f, true)
    T.eq(#chat.sent, 0)
    T.eq(#menuRows(), 0)
    chat.Done()
end)

T.test("craft: hovering the profession's name says Shift-click links it", function()
    local ns = load()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    function tip:SetOwner(o) self.__owner = o end
    function tip:GetOwner() return self.__owner end
    function tip:IsOwned(o) return self.__owner == o end
    tip.__lines = {}
    function tip:AddLine(t) self.__lines[#self.__lines + 1] = t end
    local f = open(ns)
    f.who:GetScript("OnEnter")(f.who)
    T.truthy(GameTooltip:IsShown())
    local all = tip.__lines
    T.truthy(table.concat(all, " | "):find("Shift-click", 1, true), table.concat(all, " | "))
    f.who:GetScript("OnLeave")(f.who)
    T.falsy(GameTooltip:IsShown())
end)

T.test("craft: mogul_owns_professions_no_window", function()
    stub.Load({ before = function()
        PW.world({})()
        stub.bindings.TOGGLEPROFESSIONBOOK = { "K" }
        _G.DaylightMogul = mogul({ 1, 3 }, function() return true end)
    end })
    local ns = stub.craft
    T.eq(DaylightUI.craftOwnWindow, false, "ours isn't the window")
    T.eq(DaylightUI.craftMogul, true, "Mogul's is")
    T.isnil(ns.Window.frame, "nothing built")
    PW.Open(185)
    frame(20)
    T.eq(ProfessionsFrame:GetParent(), UIParent, "the game's frame is left to Mogul, not parked by us")
    T.isnil(stub.overrides.K, "the Professions key is left to Mogul")
    T.isnil(_G.DaylightUICraftKey, "no key button of ours")
    local note
    for _, item in ipairs(ns.OPTIONS.pages[1].groups[1].items) do
        if item.type == "text" then note = item end
    end
    T.truthy(note, "the options page has a note")
    T.eq(note.label, "DaylightMogul's profession window is in use.")
    T.eq(note.hidden(function() end), false, "shown while Mogul owns it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    _G.DaylightMogul = nil
end)

T.test("craft: an absent, older, unsure or broken DaylightMogul leaves ours as it is", function()
    local cases = {
        { nil, "absent" },
        { mogul({ 1, 2 }, function() return true end), "API 1.2: no Craft yet" },
        { mogul({ 1, 3 }, function() return false end), "says it doesn't own it" },
        { mogul({ 1, 3 }, function() error("boom") end), "Owns errors" },
        { mogul({ 1, 3 }, nil), "no Owns" },
        { mogul("junk", function() return true end), "a junk version" },
        { { API = "junk" }, "a junk API" },
    }
    for _, c in ipairs(cases) do
        stub.Load({ before = function() PW.world({})(); _G.DaylightMogul = c[1] end })
        T.eq(DaylightUI.craftOwnWindow, true, c[2])
        T.falsy(DaylightUI.craftMogul, c[2])
        T.truthy(stub.craft.Window.frame, c[2] .. ": ours built")
        for _, item in ipairs(stub.craft.OPTIONS.pages[1].groups[1].items) do
            if item.type == "text" then T.eq(item.hidden(function() end), true, c[2] .. ": no note") end
        end
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
    _G.DaylightMogul = nil
end)

T.test("craftworld_cooldowns", function()
    local p = PW.Sample()
    p[1].recipes[2].cooldown = 3600
    load({ profs = p })
    PW.Open(197)
    local get = C_TradeSkillUI.GetRecipeCooldown
    T.isnil((get(102)), "no cooldown before a cast")
    C_TradeSkillUI.CraftRecipe(102, 1)
    PW.Cast()
    local cd, isDay, charges, max = get(102)
    T.eq(cd, 3600)
    T.eq(isDay, false)
    T.eq(charges, 0)
    T.eq(max, 0)
    T.isnil((get(101)), "a recipe with no cooldown stays free")
    PW.Cooldown(102, nil)
    T.isnil((get(102)), "cleared by hand")
end)

local function cooldownText(ns)
    local line = page(ns).recipe.cooldown
    return line and line:IsShown() and line.text:GetText() or nil
end

T.test("craft: a recipe on cooldown says how long, and Create waits", function()
    local p = PW.Sample()
    p[1].recipes[2].cooldown = 5 * 3600 + 4 * 60
    local ns = load({ profs = p })
    open(ns)
    ns.List.lines[102]:Click()
    frame(5)
    T.isnil(cooldownText(ns), "nothing while it's ready")
    T.falsy(footer(ns).buttons[1].off)
    ns.Make.Create()
    PW.Cast()
    frame(10)
    local text = cooldownText(ns)
    T.truthy(text and text:find(COOLDOWN_REMAINING or "Cooldown remaining:", 1, true), tostring(text))
    T.truthy(text:find("5 h 4 min", 1, true) or text:find("5 Hr 4 Min", 1, true), text)
    T.truthy(footer(ns).buttons[1].off, "can't be made until it's ready")
    T.truthy(footer(ns).buttons[2].off)
    PW.Cooldown(102, 3600, true)
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    T.truthy(cooldownText(ns):find(COOLDOWN_EXPIRES_AT_MIDNIGHT or "Cooldown expires at midnight", 1, true))
    PW.Cooldown(102, 3600, false, 1, 2)
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    ns.Make.Paint(ns.Make.recipe)
    T.truthy(cooldownText(ns):find("1/2", 1, true), "charges")
    T.falsy(footer(ns).buttons[1].off, "a charge left can be spent")
    PW.Cooldown(102, nil)
    ns.Recipe.Fill(page(ns).recipe, ns.Make.recipe, true)
    ns.Make.Paint(ns.Make.recipe)
    T.isnil(cooldownText(ns), "gone once ready")
    T.falsy(footer(ns).buttons[1].off)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Skill-up chance: the client only says a recipe's color; the ranges are the game's
-- own data (Craft/SkillUps.lua), shown only while they agree with that color.
T.test("craft: each row shows its skill-up chance; gray and unknown ones none", function()
    local ns = load()
    ns.SkillUps[102] = 125 * 1000 + 175   -- Bolt of Silk Cloth: yellow 125, green 150, gray 175
    open(ns)
    local function chance(id)
        local b = ns.List.lines[id]
        return b.chance and b.chance:IsShown() and b.chance:GetText() or nil
    end
    T.eq(ns.DEFAULTS.skillUps, false, "off as shipped")
    T.isnil(chance(101), "off: no chance")
    DaylightUI:Set("Professions", "skillUps", true)
    ns.List.Soon()
    frame(2)
    T.eq(chance(101), "100%", "orange always gives a point")
    T.eq(chance(102), "54%", "yellow at 148: (175 - 148) / (175 - 125)")
    T.rgb({ ns.List.lines[102].chance:GetTextColor() }, { DaylightUI.Style.Accent() }, "a number that pops")
    T.isnil(chance(103), "gray: none")
    ns.SkillUps[102] = 160 * 1000 + 200   -- this range says orange at 148, the client says yellow
    ns.List.Soon()
    frame(2)
    T.isnil(chance(102), "a range that disagrees with the client's color shows nothing")
end)

T.test("craft: the picked recipe shows its range as a bar, your skill marked, and the chance", function()
    local ns = load()
    ns.SkillUps[102] = 125 * 1000 + 175
    DaylightUI:Set("Professions", "skillUps", true)
    open(ns)
    ns.Window.Pick(102)
    frame(10)
    local b = page(ns).recipe.stack.pools.range and page(ns).recipe.stack.pools.range[1]
    T.truthy(b and b:IsShown(), "the range piece")
    T.truthy(string.find(b.you:GetText(), "148", 1, true), "You: 148")
    T.truthy(string.find(b.odds:GetText(), "54%", 1, true), "the chance")
    local shown = 0
    for _, bar in ipairs(b.parts) do if bar:IsShown() then shown = shown + 1 end end
    T.eq(shown, 4, "orange, yellow, green and gray")
    T.eq(b.marks[1]:GetText(), "125"); T.eq(b.marks[2]:GetText(), "150"); T.eq(b.marks[3]:GetText(), "175")
    T.rgb({ b.marks[2]:GetTextColor() }, ns.Data.Color(ns.Data.EASY), "green's number in green")
    local tick = select(4, b.tick:GetPoint(1))
    local yellowAt = select(4, b.parts[2]:GetPoint(1))
    local greenAt = select(4, b.parts[3]:GetPoint(1))
    T.truthy(tick > yellowAt and tick < greenAt, "the marker sits in yellow")
    ns.Window.Pick(103)
    frame(10)
    T.falsy(b:IsShown(), "no range known: no bar")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Favorites and tracking are the game's own lists (its list's right-click menu, its
-- Track checkbox); the game's objective tracker shows tracked recipes, but Daylight
-- UI's quest tracker takes its place, so a small panel of ours shows them then.
local function rightClick(b) b:GetScript("OnClick")(b, "RightButton") end

local function menu(fn)
    local W = DaylightUI.Widgets
    local was, got = W.OpenMenu, nil
    W.OpenMenu = function(owner, keys, values, current, onPick, width, opts) got = { keys = keys, values = values, pick = onPick, opts = opts } end
    fn()
    W.OpenMenu = was
    return got
end

T.test("craft: a favorite goes to the top under Favorites, through the game's own call", function()
    local ns = load()
    open(ns)
    local got = menu(function() rightClick(ns.List.lines[103]) end)
    T.truthy(got and got.opts and got.opts.atCursor, "a right-click menu at the mouse")
    T.eq(got.values.favorite, BATTLE_PET_FAVORITE or "Set Favorite")
    got.pick("favorite")
    frame(5)
    T.eq(PW.Calls("SetRecipeFavorite")[1][1], 103)
    T.eq(heads(ns), "FAVORITES, MATERIALS, CLOTH ARMOR")
    T.eq(string.match(names(ns), "^[^,]+"), "Brown Linen Shirt", "first in the list")
    local again = menu(function() rightClick(ns.List.lines[103]) end)
    T.eq(again.values.favorite, BATTLE_PET_UNFAVORITE or "Remove Favorite")
    again.pick("favorite")
    frame(5)
    T.eq(heads(ns), "MATERIALS, CLOTH ARMOR", "back in its category")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's favorite list comes back as a new read of the list: the same
-- profession, so the rows it pushes down glide there rather than jump.
T.test("craft: a favorite pushes the rows under it down with a glide", function()
    local ns = load()
    open(ns)
    local row = ns.List.lines[102]
    local function y(b)
        local _, _, _, _, oy = b:GetPoint(1)
        return oy
    end
    local from = y(row)
    menu(function() rightClick(ns.List.lines[103]) end).pick("favorite")
    stub.RunTimers()
    row = ns.List.lines[102]
    T.truthy(-row.stackY < from, "Bolt of Silk Cloth has a lower spot")
    T.near(y(row), from, 0.5, "it starts from where it was")
    frame(20)
    T.near(y(row), -row.stackY, 0.5, "and glides there")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the recipe side's Favorite and Track links say what a click does and do it", function()
    local ns = load()
    DaylightUI.questsOwnTracker = true
    open(ns)
    ns.Window.Pick(102)
    frame(10)
    local acts = ns.Recipe.acts
    T.truthy(acts and acts:IsShown())
    T.eq(acts.track.text:GetText(), PROFESSIONS_TRACK_RECIPE or "Track Recipe")
    acts.track:Click()
    frame(5)
    T.eq(PW.Calls("SetRecipeTracked")[1][1], 102)
    T.eq(PW.Calls("SetRecipeTracked")[1][3], false, "not a recraft")
    T.eq(ns.Recipe.acts.track.text:GetText(), PROFESSIONS_UNTRACK_RECIPE or "Untrack")
    ns.Recipe.acts.fav:Click()
    frame(5)
    T.eq(PW.Calls("SetRecipeFavorite")[1][1], 102)
    T.eq(heads(ns), "FAVORITES, MATERIALS, CLOTH ARMOR")
    DaylightUI.questsOwnTracker = nil
end)

T.test("craft: tracked recipes show in a small panel of ours, have / need, only while the game's tracker is gone", function()
    local ns = load({ tracked = { 101 } })
    T.isnil(ns.Track.holder, "the game's tracker shows them: nothing of ours")
    DaylightUI.questsOwnTracker = true
    ns.Track.Fill()
    frame(10)
    local h = ns.Track.holder
    T.truthy(h and h:IsShown(), "the panel")
    T.eq(h:GetAlpha(), 1, "faded in")
    T.eq(h.heads[1].text:GetText(), "Azure Silk Hood")
    T.eq(h.mats[1].count:GetText(), "5 / 2", "what you hold, as the recipe side says"); T.eq(h.mats[1].name:GetText(), "Bolt of Silk Cloth")
    T.rgb({ h.mats[1].count:GetTextColor() }, DaylightUI.Style.INK.GOOD, "enough: done")
    T.eq(h.mats[2].count:GetText(), "3 / 2")
    PW.SetBag(2321, 1)
    stub.FireEvent("BAG_UPDATE_DELAYED")
    frame(3)
    T.eq(h.mats[2].count:GetText(), "1 / 2", "the bags change, the count follows")
    T.rgb({ h.mats[2].count:GetTextColor() }, { DaylightUI.Style.Accent() }, "short: a number that pops")
    h.heads[1]:GetScript("OnClick")(h.heads[1], "LeftButton")
    T.eq(PW.Calls("OpenRecipe")[1][1], 101, "a click opens the recipe")
    local got = menu(function() h.heads[1]:GetScript("OnClick")(h.heads[1], "RightButton") end)
    got.pick("untrack")
    frame(20)
    T.eq(PW.Calls("SetRecipeTracked")[1][2], false, "untracked")
    T.falsy(h:IsShown(), "nothing tracked: the panel fades away")
    DaylightUI.questsOwnTracker = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: with SkillUp Forever on, its link hands the game's window back until it closes", function()
    stub.Load({ before = function() PW.world({})(); stub.loadedAddOns.SkillUpForever = true end })
    local ns = stub.craft
    PW.Load()
    frame(3)
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f))
    local link = ns.Spells.row.skillup
    T.truthy(link:IsShown(), "the link shows")
    link:Click()
    frame(10)
    T.falsy(DaylightUI.Win.IsOpen(f), "ours steps aside")
    T.eq(ProfessionsFrame:GetParent(), UIParent, "the game's window is back")
    -- While parked it was pinned above ours with an offset in the tiny holder's
    -- units; handed back with that pin it sat thousands of units off screen.
    local _, rel, _, x, y = ProfessionsFrame:GetPoint(1)
    T.eq(rel, UIParent, "no longer hung on the hidden Daylight UI window")
    T.truthy(math.abs(x) < 3000 and math.abs(y) < 3000, "on screen: " .. tostring(x) .. ", " .. tostring(y))
    PW.Open(185)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "another profession stays in the game's window")
    T.eq(ProfessionsFrame:GetParent(), UIParent)
    PW.Close()
    frame(10)
    open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "the next open is ours again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the header's swap button hands over to the game's window and it stays picked", function()
    local ns = load()
    PW.Load()
    frame(3)
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.truthy(f.swap:IsShown(), "the swap button sits in the header")
    f.swap:Click()
    frame(10)
    T.eq(DaylightUI:Get("Professions", "enabled"), false, "the pick is saved")
    T.eq(DaylightUI.craftOwnWindow, false)
    T.falsy(DaylightUI.Win.IsOpen(f), "ours steps aside")
    T.eq(ProfessionsFrame:GetParent(), UIParent, "the game's window is back")
    T.truthy(ProfessionsFrame:IsVisible(), "and shows")
    T.truthy(ns.Swap.it.link:IsShown(), "with its way back")
    T.falsy(ns.Window.Covers(), "the skins may dress it")
    T.isnil(ns.Key.Spell(), "the Professions key is the game's again")
    PW.Close()
    frame(10)
    T.eq(ProfessionsFrame:GetParent(), UIParent, "never parked while it's the pick")
    PW.Open(185)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "the next profession opens in the game's window")
    T.truthy(ProfessionsFrame:IsVisible())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- From a player's screenshot: the game's Create All button stretched across the
-- screen. It fits itself to its label and never shrinks, and while held aside
-- (scale 0.001) its label measured hundreds of times too wide.
T.test("craft: the game's buttons sized while held aside come back their real size", function()
    local ns = load()
    PW.Load()
    frame(3)
    local f = open(ns)
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside)
    stub.FireEvent("TRADE_SKILL_LIST_UPDATE")   -- the game refits it while it's aside
    frame(3)
    f.swap:Click()
    frame(10)
    T.eq(ProfessionsFrame:GetParent(), UIParent, "the game's window is back")
    local all = ProfessionsFrame.CraftingPage.CreateAllButton
    local fits = #"Create All [3]" * 7 + 30   -- its label plus the game's padding
    T.eq(all:GetWidth(), fits, "Create All fits its label, not the one measured aside")
    stub.FireEvent("TRADE_SKILL_LIST_UPDATE")
    T.eq(all:GetWidth(), fits, "and the game's next refit keeps it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player with Glowey's Recipes: another addon put the parked window back on the
-- screen. Its Create All button kept the width it measured while tiny (a red band
-- across the screen), and Daylight UI's window never opened again that session.
T.test("craft: a window another addon puts back on the screen has its real size, and ours opens the next time", function()
    local ns = load()
    PW.Load()
    frame(3)
    local f = open(ns)
    stub.FireEvent("TRADE_SKILL_LIST_UPDATE")   -- the game refits it while it's aside
    frame(3)
    ProfessionsFrame:SetParent(UIParent)
    frame(10)
    T.falsy(DaylightUI.Win.IsOpen(f), "ours steps aside")
    local all = ProfessionsFrame.CraftingPage.CreateAllButton
    T.eq(all:GetWidth(), #"Create All [3]" * 7 + 30, "Create All fits its label")
    local _, rel = ProfessionsFrame:GetPoint(1)
    T.truthy(rel == nil or rel == UIParent, "and it isn't left hanging on ours")
    ProfessionsFrame:Hide()
    frame(10)
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "closed: held aside again")
    PW.Open(197)
    frame(10)
    T.truthy(DaylightUI.Win.IsOpen(f), "the next time, ours opens")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the game's window's button switches back to Daylight UI's, no reload", function()
    local ns = load({ enabled = false })
    PW.Open(197)
    frame(5)
    T.isnil(ns.Window.frame, "nothing built while the game's is picked")
    local b = ns.Swap.it.link
    T.truthy(b and b:IsShown(), "the game's window has the switch")
    T.eq(b:GetParent(), ProfessionsFrame, "it rides on the game's window")
    b:Click()
    frame(20)
    T.eq(DaylightUI:Get("Professions", "enabled"), true, "the pick is saved")
    local f = ns.Window.frame
    T.truthy(f and DaylightUI.Win.IsOpen(f), "ours takes over the open profession")
    T.eq(f.title:GetText(), "Tailoring")
    T.eq(ProfessionsFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's frame is held aside")
    T.falsy(b:IsShown(), "the button is gone with the game's look")
    T.truthy(ns.Window.Covers())
    T.truthy(ns.Key.Spell(), "the Professions key opens ours again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: the game's window lent by the SkillUp link has the way back", function()
    stub.Load({ before = function() PW.world({})(); stub.loadedAddOns.SkillUpForever = true end })
    local ns = stub.craft
    PW.Load()
    frame(3)
    local f = open(ns)
    ns.Spells.row.skillup:Click()
    frame(10)
    T.truthy(ns.Swap.it.link:IsShown(), "shown while lent")
    ns.Swap.it.link:Click()
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f), "ours again")
    T.eq(DaylightUI:Get("Professions", "enabled"), true)
    T.falsy(ns.Swap.it.link:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: without SkillUp Forever, no SkillUp link", function()
    local ns = load()
    PW.Load()
    frame(3)
    open(ns)
    T.falsy(ns.Spells.row.skillup:IsShown())
end)

T.test("craft: long chip words (Spanish) wrap to more rows inside the list, and the list starts under them", function()
    stub.Load({ before = PW.world(), locale = function(L)
        L["Skill-ups"], L["Have materials"] = "Aumentos de habilidad", "Componentes disponibles"
        L["Profit"], L["Slot"] = "Beneficio", "Ranura"
    end })
    local ns = stub.craft
    open(ns)
    local list = page(ns).list
    list.profit:Show()   -- as with Auction House prices known
    ns.List.LayoutChips(list)
    local W = DaylightUI.Widgets
    local width, lowest = list:GetWidth(), 0
    for _, key in ipairs({ "skill", "mats", "profit", "slot" }) do
        local b = list[key]
        T.truthy(b:IsShown(), key .. " shows")
        local _, _, _, x, y = b:GetPoint(1)
        T.truthy(x + b:GetWidth() <= width - ns.List.EDGE, key .. " stays inside the list")
        lowest = math.max(lowest, -y + W.CHIP_HEIGHT)
    end
    T.truthy(lowest > ns.List.CHIPS_Y + W.CHIP_HEIGHT, "they took more than one row")
    local sf, top = list.stack.scroll, nil
    for i = 1, sf:GetNumPoints() do
        local point, _, _, _, y = sf:GetPoint(i)
        if point == "TOPLEFT" then top = y end
    end
    T.truthy(top and -top >= lowest, "the recipes start under the last row of chips")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Speed: what a bag change and item info cost while the window is open.

-- How many recipes the list reads from the game while `work` runs.
local function recipeReads(work)
    local TS = C_TradeSkillUI
    local real, n = TS.GetRecipeInfo, 0
    TS.GetRecipeInfo = function(...) n = n + 1; return real(...) end
    work()
    TS.GetRecipeInfo = real
    return n
end

T.test("craft speed: bags moving only count again; no recipe is read again", function()
    local ns = load()
    open(ns)
    local reads = recipeReads(function()
        PW.SetBag(2589, 6)
        frame(3)
    end)
    T.eq(reads, 0, "the counts are read in place")
    T.eq(ns.List.lines[104].value:GetText(), "3", "and the count still follows")
end)

T.test("craft speed: a bag change that moves no count redraws nothing", function()
    local ns = load()
    open(ns)
    local renders, render = 0, ns.List.Render
    ns.List.Render = function(...) renders = renders + 1; return render(...) end
    PW.SetBag(9999, 1)   -- something no recipe uses
    frame(3)
    ns.List.Render = render
    T.eq(renders, 0)
end)

T.test("craft speed: item info for an item the list doesn't wait for reads nothing; a loading name is read", function()
    local hidden = true
    local ns = load()
    local real = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function(id, ...)
        if hidden and id == 2589 then return nil end
        return real(id, ...)
    end
    open(ns)
    T.truthy(not (ns.List.lines[104].sub:GetText() or ""):find("Linen Cloth", 1, true), "Linen Cloth hasn't loaded")
    hidden = false
    stub.FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true)
    frame(3)
    T.truthy((ns.List.lines[104].sub:GetText() or ""):find("Linen Cloth", 1, true), "it loads: read again")
    ns.Data.unloaded = false   -- everything shown has loaded now
    local reads = recipeReads(function()
        for i = 1, 5 do stub.FireEvent("GET_ITEM_INFO_RECEIVED", 50000 + i, true) end
        frame(3)
    end)
    C_Item.GetItemNameByID = real
    T.eq(reads, 0, "someone else's item: nothing read")
end)

T.test("craft speed: the tracked panel ignores item info unless a name is loading, and uses the cached schematic", function()
    local ns = load({ tracked = { 101 } })
    DaylightUI.questsOwnTracker = true
    ns.Track.Fill()
    frame(10)
    local TS = C_TradeSkillUI
    local fills, fill = 0, ns.Track.Fill
    ns.Track.Fill = function(...) fills = fills + 1; return fill(...) end
    local schematics, real = 0, TS.GetRecipeSchematic
    TS.GetRecipeSchematic = function(...) schematics = schematics + 1; return real(...) end
    for i = 1, 5 do stub.FireEvent("GET_ITEM_INFO_RECEIVED", 50000 + i, true) end
    frame(3)
    T.eq(fills, 0, "nothing tracked waits for item info")
    PW.SetBag(2321, 1)
    frame(3)
    ns.Track.Fill, TS.GetRecipeSchematic = fill, real
    T.eq(fills, 1, "the bags change: one draw")
    T.eq(schematics, 0, "a schematic never changes: read once")
    T.eq(ns.Track.holder.mats[2].count:GetText(), "1 / 2", "the count follows")
    DaylightUI.questsOwnTracker = nil
end)

-- A long Create all with a long list open: every craft uses materials (the bags'
-- event) and, as the game's own list reads its counts again then, the list event
-- too. A row's count rolls in place; nothing else is laid out again, so rows don't
-- flicker or restart their moves and nothing drops frames.
local function longList(n)
    local profs = PW.Sample()
    local list = profs[1].recipes
    for i = 1, n do
        list[#list + 1] = { id = 1000 + i, name = "Pattern " .. i, cat = i % 2 == 0 and 10 or 11, difficulty = i % 4,
            mats = { { 4306, 1 + i % 3 } }, out = 4305, quality = 1 }
    end
    return profs
end

-- How often each stack lays itself out from scratch, and how many rows it makes.
local function layouts(ns)
    local out = { list = 0, rows = 0, recipe = 0 }
    local p = page(ns)
    local ls, rs = p.list.stack, p.recipe.stack
    local lb, ll, rb = ls.Begin, ls.Line, rs.Begin
    ls.Begin = function(...) out.list = out.list + 1; return lb(...) end
    ls.Line = function(...) out.rows = out.rows + 1; return ll(...) end
    rs.Begin = function(...) out.recipe = out.recipe + 1; return rb(...) end
    out.stop = function() ls.Begin, ls.Line, rs.Begin = nil, nil, nil end
    return out
end

local function createAll20(listEvent)
    local ns = load({ profs = longList(150), bags = { [4306] = 80, [4305] = 5, [2321] = 3, [2589] = 1 } })
    open(ns)
    ns.Window.Pick(102)
    frame(10)
    T.eq(footer(ns).buttons[2].text:GetText(), "Create all [20]")
    local work = layouts(ns)
    footer(ns).buttons[2]:Click()
    for _ = 1, 20 do
        PW.Cast()
        if listEvent then stub.FireEvent("TRADE_SKILL_LIST_UPDATE") end
        frame(2)
    end
    frame(10)
    work.stop()
    return ns, work
end

T.test("craft speed: a 20-craft Create all with a long list lays nothing out again", function()
    for _, listEvent in ipairs({ false, true }) do
        local ns, work = createAll20(listEvent)
        local how = listEvent and " (with the list event)" or " (bags only)"
        -- List layouts / rows made / recipe side layouts, over the 20 crafts.
        T.eq(work.list .. " / " .. work.rows .. " / " .. work.recipe, "0 / 0 / 0",
            "neither side is laid out again per craft" .. how)
        local lines = ns.List.lines
        T.eq(lines[102].value:GetText(), "", "the silk is used up: no count" .. how)
        T.eq(lines[1001].value:GetText(), "", "another recipe of silk follows too" .. how)
        T.eq(lines[101].value:GetText(), "1", "Azure Silk Hood: one from the bolts made" .. how)
        T.truthy(lines[102].lineSpec.recipe == ns.List.data.byID[102], "the row holds the recipe now read" .. how)
        local head = page(ns).recipe.stack.pieces[1]
        T.eq(head.value:GetText(), "Missing materials", "the recipe side follows" .. how)
        T.falsy(ns.Make.row:IsShown(), "done: the footer is back" .. how)
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)

-- The game's list event comes after every craft (it counts again from it). Reading
-- every recipe again for it made a long list drop frames on each craft of a run;
-- only a skill point (colors move) or a changed list needs that.
T.test("craft speed: the game's list event after a craft reads no recipe again; a skill point does", function()
    local ns = load()
    open(ns)
    local reads = recipeReads(function()
        PW.SetBag(2589, 6)
        stub.FireEvent("TRADE_SKILL_LIST_UPDATE")
        frame(3)
    end)
    T.eq(reads, 0, "only the counts moved")
    T.eq(ns.List.lines[104].value:GetText(), "3", "and they follow")
    PW.state.profs[1].recipes[1].difficulty = 1   -- the hood, orange to yellow
    reads = recipeReads(function()
        PW.SkillUp()
        frame(3)
    end)
    T.truthy(reads > 0, "a skill point reads every recipe again")
    T.eq(ns.List.data.byID[101].difficulty, 1, "the new color is read")
    -- A skill point with no list event after it reads them too.
    PW.state.profs[1].recipes[1].difficulty = 2
    PW.state.profs[1].rank = PW.state.profs[1].rank + 1
    stub.FireEvent("SKILL_LINES_CHANGED")
    frame(3)
    T.eq(ns.List.data.byID[101].difficulty, 2, "read on the skill line's own event")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Most recipes share a few materials, and every craft counted the bags once per
-- material of every recipe known.
T.test("craft speed: a craft counts each material in the bags once, however many recipes use it", function()
    local ns = load({ profs = longList(150), bags = { [4306] = 80, [4305] = 5, [2321] = 3, [2589] = 1 } })
    open(ns)
    local real, n = C_Item.GetItemCount, 0
    C_Item.GetItemCount = function(...) n = n + 1; return real(...) end
    PW.SetBag(4306, 60)
    frame(3)
    local counts = n
    n = 0
    ns.List.Soon()   -- a whole read (a favorite, a learned recipe)
    frame(3)
    C_Item.GetItemCount = real
    T.truthy(counts < 20, "counted again: each material once, not per recipe (" .. counts .. ")")
    T.truthy(n < 20, "read again: the same (" .. n .. ")")
    T.eq(ns.List.lines[1001].value:GetText(), "30", "the counts still follow")
end)

-- An item the server never sends (or sends with no name) answers every time it's
-- asked for, and each read asks again: the whole list was read again on every
-- answer, for as long as the window was open. Any item at all answering read it
-- again too while one was missing.
T.test("craft speed: an item whose name never comes reads the list again only a few times", function()
    local ns = load()
    local real = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function(id, ...)
        if id == 2589 then return nil end
        return real(id, ...)
    end
    open(ns)
    local reads, read = 0, ns.Data.Read
    ns.Data.Read = function(...) reads = reads + 1; return read(...) end
    for _ = 1, 20 do
        stub.FireEvent("GET_ITEM_INFO_RECEIVED", 2589, true)   -- answered, still no name
        frame(2)
        stub.FireEvent("GET_ITEM_INFO_RECEIVED", 50000, true)  -- someone else's item
        frame(2)
    end
    stub.FireEvent("GET_ITEM_INFO_RECEIVED", 2589, false)   -- the server has no such item
    frame(2)
    ns.Data.Read = read
    C_Item.GetItemNameByID = real
    T.eq(reads, ns.Data.ITEM_TRIES, "a few tries, then it stops")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft speed: with Have materials on, a recipe run out of materials still leaves the list", function()
    local ns = load()
    open(ns)
    ns.List.pane.mats:Click()
    frame(3)
    T.truthy(ns.List.lines[102] and ns.List.lines[102]:IsShown(), "Bolt of Silk Cloth: two can be made")
    footer(ns).buttons[2]:Click()
    PW.Cast()
    frame(3)
    T.eq(ns.List.lines[102].value:GetText(), "1", "one left: the count follows in place")
    PW.Cast()
    frame(10)
    T.isnil(ns.List.lines[102], "none left: gone from the list")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Training a new rank gives the profession a new spell (Apprentice to
-- Journeyman Blacksmithing). The tabs kept the old one, so the tab cast a spell
-- no longer known and its profession never opened until a reload.
T.test("craft: a profession's tab casts its new spell after training a rank", function()
    local ns = load()
    local f = open(ns)
    local cook
    for _, t in ipairs(f.tabs) do if t.text:GetText() == "Cooking" then cook = t end end
    T.truthy(cook, "a Cooking tab")
    PW.Close()
    frame(5)
    for _, p in ipairs(PW.state.profs) do if p.name == "Cooking" then p.spellID = 3102 end end
    f = open(ns)
    for _, t in ipairs(f.tabs) do if t.text:GetText() == "Cooking" then cook = t end end
    cook.GetLeft = function() return 400 end
    cook.GetBottom = function() return 500 end
    cook:GetScript("OnEnter")(cook)
    T.eq(_G.DaylightUICraftTab:GetAttribute("spell"), 3102, "the rank just trained")
    stub.Key(stub.SecureClick, _G.DaylightUICraftTab, "LeftButton", false)
    frame(20)
    T.eq(f.title:GetText(), "Cooking", "it opens")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft: in controller mode, any profile, Select reaches the tracked recipes; Y gives a recipe's menu", function()
    local ns = load({ tracked = { 101 } })
    DaylightUI.questsOwnTracker = true
    ns.Track.Fill()
    frame(10)
    local h, Pad = ns.Track.holder, DaylightUI.Pad
    local m = { shownFrames = {}, isUIFocused = false }
    function m:FrameShown(f) self.shownFrames[#self.shownFrames + 1] = f; self.focused = f; if f.FocusGamepad then f:FocusGamepad() end end
    function m:FrameHidden(f)
        for i, v in ipairs(self.shownFrames) do if v == f then table.remove(self.shownFrames, i) break end end
        if self.focused == f then if f.UnfocusGamepad then f:UnfocusGamepad() end; self.focused = nil end
    end
    function m:GetActiveFrame() return self.focused end
    _G.GamepadMode = { FrameControlsManager = m }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    local key = Pad.KeyOf("MENU_LEFT")
    T.falsy(DaylightUI.DB.General().padFeatures, "a profile without the flag")
    ns.Track.SetupPad()   -- as at login
    h:SetAlpha(0.4)       -- still easing in
    Pad.HudChanged()
    T.eq(stub.overrides[key] and stub.overrides[key].click, Pad.HUD_NEXT, "reachable while it eases in")
    stub.PressKey(key)
    T.eq(m:GetActiveFrame(), h, "the recipes have the D-pad")
    T.eq(h.padFirst(), h.heads[1], "on the first recipe")
    local y = h.padKeys[1]
    T.eq(y.key, "Y")
    T.truthy(y.when(h.heads[1]))
    _G.GamepadMode, _G.InputUtil = nil, nil
    DaylightUI.questsOwnTracker = nil
end)

T.test("craft on a controller: A on Stop stops the crafting", function()
    local ns = load()
    local pad = require("padhand").On()
    open(ns)
    footer(ns).buttons[1]:Click()
    pad.At(ns.Make.row.stop)
    T.truthy(stub.overrides.PAD1, "A is taken on Stop")
    T.eq(_G[stub.overrides.PAD1.click]:GetAttribute("macrotext"), "/stopcasting")
    pad.At(ns.Make.box)
    T.isnil(stub.overrides.PAD1, "and the game's again elsewhere")
end)

-- Herbalism's Gardening opens only by casting its spell, never by OpenTradeSkill.
T.test("craft on a controller: A on a tab, LB and RB cast the profession's spell, so Herbalism opens too", function()
    local function start()
        local profs = PW.Sample()
        profs[2].craftingUI, profs[2].castOnly = nil, true
        profs[2].recipes = { { id = 301, name = "Incense Candle", cat = 20, difficulty = 1, mats = { { 2672, 1 } }, out = 2679, quality = 1 } }
        local ns = load({ profs = profs })
        local pad = require("padhand").On()
        local f = open(ns)
        T.eq(f.tabs[2].text:GetText(), "Herbalism")
        return pad, f
    end
    local pad, f = start()
    pad.At(f.tabs[2])
    T.truthy(stub.overrides.PAD1, "A is taken on another profession's tab")
    pad.A()
    frame(20)
    T.eq(f.title:GetText(), "Herbalism", "A opens it")
    T.eq(f.tab, 182)
    pad.At(f.tabs[2])
    T.isnil(stub.overrides.PAD1, "the open profession's tab casts nothing")

    pad, f = start()
    pad.Press("PADRSHOULDER")
    frame(20)
    T.eq(f.title:GetText(), "Herbalism", "RB steps onto it")
    pad.Press("PADRSHOULDER")
    frame(20)
    T.truthy(f.title:GetText() ~= "Herbalism", "and off it again: " .. tostring(f.title:GetText()))
    pad.Press("PADLSHOULDER")
    frame(20)
    T.eq(f.title:GetText(), "Herbalism", "LB goes back")
end)

-- Forever ticket: Lesser Mana Oil showed Purple Lotus with no name, even with the
-- mouse on it. A big list asks for many items at once; one the game turned down was
-- never waited for again.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("craft: a material the game turned down at first gets its name when it loads later (" .. game .. ")", function()
        stub.Load({ before = PW.world(), game = game ~= "forever" and game or nil })
        local ns = stub.craft
        local missing, real, request = true, C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID
        local asked = 0
        C_Item.GetItemNameByID = function(id, ...)
            if missing and id == 2589 then return nil end
            return real(id, ...)
        end
        C_Item.RequestLoadItemDataByID = function(id) if id == 2589 then asked = asked + 1 end end
        open(ns)
        local function named() return (ns.List.lines[104].sub:GetText() or ""):find("Linen Cloth", 1, true) ~= nil end
        T.falsy(named(), "not loaded")
        stub.FireEvent("GET_ITEM_INFO_RECEIVED", 2589, false)
        stub.FireEvent("ITEM_DATA_LOAD_RESULT", 2589, false)
        frame(3)
        T.eq(asked, 1, "asked for again")
        missing = false
        stub.FireEvent("ITEM_DATA_LOAD_RESULT", 2589, true)
        frame(3)
        T.truthy(named(), "its name is there")
        for _ = 1, 20 do stub.FireEvent("GET_ITEM_INFO_RECEIVED", 2589, false); frame(2) end
        T.eq(asked, 1, "loaded: never asked for again")
        C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID = real, request
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("craft: an item the game never has is asked for a few times, then left alone", function()
    local ns = load()
    local real, request, asked = C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID, 0
    C_Item.GetItemNameByID = function(id, ...) if id ~= 2589 then return real(id, ...) end end
    C_Item.RequestLoadItemDataByID = function(id) if id == 2589 then asked = asked + 1 end end
    open(ns)
    for _ = 1, 20 do stub.FireEvent("GET_ITEM_INFO_RECEIVED", 2589, false); frame(2) end
    C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID = real, request
    T.eq(asked, ns.Data.ITEM_TRIES)
end)
