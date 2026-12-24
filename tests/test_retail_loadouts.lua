local stub = require("stub")
local BW = require("bookworld")
local TW = require("talentworld")

-- Retail's talent loadouts (Book/Loadouts.lua, Book/LoadoutString.lua).

local SAME, OTHER = TW.SAVED, TW.SAVED + 1
local FROM, TO = 76033, 76103   -- the point that differs between the two loadouts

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

-- Two loadouts: the talents in use, and one with a spec talent moved.
local function open(spec)
    spec = spec or {}
    spec.left = spec.left or { 0, 0, 0 }
    spec.loadouts = spec.loadouts or { { name = "Raid" }, { name = "Keys", ranks = { [FROM] = 0, [TO] = 2 } } }
    if spec.last == nil then spec.last = SAME end
    if spec.last == false then spec.last = nil end
    stub.Load({ game = "retail", before = function()
        TW.world(spec)()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end })
    stub.SetScreen(2560, 1440, 0.64)
    BW.Open(BW.TALENTS)
    frame(30)
    local ns = stub.book
    return ns.Window.frame.pages.talents, ns
end

-- Take back one talent nothing else hangs on.
local function drop(ns)
    local C = TW.state.nodes
    for i = #C, 1, -1 do
        local n = ns.Talents.data.byID[C[i].id]
        if n and not n.picks and ns.Spend.CanRefund(n) and ns.Spend.Refund(n) then
            ns.Talents.Fill(ns.Talents.page)
            if not ns.Spend.Broken() then return n end
            ns.Spend.Undo()
            ns.Talents.Fill(ns.Talents.page)
        end
    end
    error("nothing to take back")
end

local function last(kind) local c = TW.Calls(kind); return c[#c] end
local function asking() local a = DaylightUI.Widgets.Asking(); return a and a.key end
local function has(text, part)
    T.truthy(string.find(tostring(text), part, 1, true), tostring(text) .. " holds " .. part)
end
local function label(page) return page.builds.text:GetText() end

T.test("retail loadouts: the button names the loadout in use, and Default when there's none", function()
    local page = open()
    has(label(page), "Raid")
    page = open({ last = false })
    has(label(page), TALENT_FRAME_DROP_DOWN_DEFAULT or "Not saved")
end)

T.test("retail loadouts: picking one learns it at once and remembers it when the cast ends", function()
    local page, ns = open()
    ns.Loadouts.Load(OTHER)
    local c = last("LoadConfig")
    T.eq(c[1], OTHER)
    T.eq(c[2], true)
    T.truthy(ns.Spend.committing, "nothing can be changed while it's learned")
    frame(30)
    T.isnil(ns.Spend.committing)
    T.eq(last("UpdateLastSelectedSavedConfigID")[2], OTHER)
    T.eq(TW.Node(TO).bought, 2)
    has(label(page), "Keys")
end)

T.test("retail loadouts: a load cut short goes back to the talents and the loadout before it", function()
    local page, ns = open()
    local before = TW.Node(TO).bought
    ns.Loadouts.Load(OTHER)
    TW.state.interrupt = true
    frame(30)
    T.isnil(ns.Spend.committing)
    T.falsy(ns.Spend.HasChanges())
    T.eq(TW.Node(TO).bought, before)
    has(label(page), "Raid")
end)

T.test("retail loadouts: waiting points are asked about first, and No keeps them", function()
    local page, ns = open()
    drop(ns)
    T.truthy(ns.Spend.HasChanges())
    ns.Loadouts.Load(OTHER)
    T.eq(asking(), "loadoutChanges")
    T.eq(#TW.Calls("LoadConfig"), 0)
    DaylightUI.Widgets.Answer(false)
    T.truthy(ns.Spend.HasChanges())
    ns.Loadouts.Load(OTHER)
    DaylightUI.Widgets.Answer(true)
    frame(30)
    T.eq(last("LoadConfig")[1], OTHER)
    has(label(page), "Keys")
end)

T.test("retail loadouts: talents saved in no loadout are asked about before they go", function()
    local _, ns = open({ last = false })
    ns.Loadouts.Load(OTHER)
    T.eq(asking(), "loadoutDefault")
    T.eq(#TW.Calls("LoadConfig"), 0)
    DaylightUI.Widgets.Answer(true)
    frame(30)
    T.eq(last("LoadConfig")[1], OTHER)
end)

T.test("retail loadouts: in a fight none is loaded, and the page says why", function()
    local page, ns = open()
    stub.combat = true
    ns.Loadouts.Load(OTHER)
    T.eq(#TW.Calls("LoadConfig"), 0)
    T.truthy(page.buildSay:IsShown())
    stub.combat = false
end)

T.test("retail loadouts: a load the game refuses says the game's reason and changes nothing", function()
    local page, ns = open()
    TW.state.loadError = "You can't do that yet."
    ns.Loadouts.Load(OTHER)
    T.eq(page.buildSay:GetText(), "You can't do that yet.")
    has(label(page), "Raid")
end)

T.test("retail loadouts: Apply saves into the loadout in use", function()
    local _, ns = open()
    drop(ns)
    ns.Talents.Fill(ns.Talents.page)
    T.truthy(ns.Spend.Apply({}))
    T.eq(last("CommitConfig")[1], SAME)
    frame(30)
    T.falsy(ns.Spend.HasChanges())
end)

T.test("retail loadouts: a new one is made under its name and then picked", function()
    local page, ns = open()
    ns.Loadouts.New()
    DaylightUIAsk.input:SetText("Delves")
    DaylightUI.Widgets.Answer(true)
    T.eq(last("RequestNewConfig")[1], "Delves")
    frame(30)
    has(label(page), "Delves")
end)

T.test("retail loadouts: a full list says so instead of asking for a name", function()
    local list = {}
    for i = 1, TW.MAX do list[i] = { name = "L" .. i } end
    local page, ns = open({ loadouts = list })
    ns.Loadouts.New()
    T.isnil(asking())
    T.truthy(page.buildSay:IsShown())
    ns.Loadouts.Import()
    T.isnil(asking())
end)

T.test("retail loadouts: a copied string reads back as the same talents", function()
    local _, ns = open()
    local LS = ns.LoadoutString
    local entries = LS.Entries(LS.Encode(TW.CONFIG), TW.CONFIG)
    local got = {}
    for _, e in ipairs(entries) do got[e.nodeID] = (got[e.nodeID] or 0) + e.ranksPurchased end
    local n = 0
    for _, node in ipairs(TW.state.nodes) do
        if node.bought > 0 then n = n + 1; T.eq(got[node.id], node.bought, "node " .. node.id) end
    end
    T.truthy(n > 50)
end)

T.test("retail loadouts: a string for another spec or older trees is refused with the game's words", function()
    local _, ns = open()
    local LS = ns.LoadoutString
    local text = LS.Encode(TW.CONFIG)
    LOADOUT_ERROR_WRONG_SPEC, LOADOUT_ERROR_TREE_CHANGED, LOADOUT_ERROR_BAD_STRING = "wrong spec", "changed", "bad"
    TW.state.spec = 250
    local got, why = LS.Entries(text, TW.CONFIG)
    T.isnil(got); T.eq(why, "wrong spec")
    TW.state.spec = nil
    TW.state.hash = { 9, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }
    got, why = LS.Entries(text, TW.CONFIG)
    T.isnil(got); T.eq(why, "changed")
    got, why = LS.Entries("hello", TW.CONFIG)
    T.isnil(got); T.eq(why, "bad")
end)

T.test("retail loadouts: an import is named, made and picked", function()
    local page, ns = open()
    local text = ns.LoadoutString.Encode(TW.CONFIG)
    ns.Loadouts.Import()
    T.eq(asking(), "loadoutImport")
    DaylightUIAsk.input:SetText(text)
    DaylightUI.Widgets.Answer(true)
    T.eq(asking(), "prompt")
    DaylightUIAsk.input:SetText("Guide")
    DaylightUI.Widgets.Answer(true)
    local c = last("ImportLoadout")
    T.eq(c[3], "Guide")
    T.eq(c[4], text)
    frame(30)
    has(label(page), "Guide")
end)

T.test("retail loadouts: only whole, applied talents are shared", function()
    local page, ns = open()
    ns.Loadouts.Copy()
    T.eq(asking(), "loadoutCopy")
    T.eq(DaylightUIAsk.input:GetText(), ns.LoadoutString.Encode(TW.CONFIG))
    DaylightUI.Widgets.CloseAsk()
    drop(ns)
    ns.Loadouts.Copy()
    T.isnil(asking())
    T.truthy(page.buildSay:IsShown())
end)

T.test("retail loadouts: the chat link is the game's own kind", function()
    local _, ns = open()
    local got
    DaylightUI.InsertLink = function(link) got = link return true end
    ns.Loadouts.Link()
    has(got, "|Htalentbuild:")
    has(got, ns.LoadoutString.Encode(TW.CONFIG))
end)

T.test("retail loadouts: rename, share bars and delete", function()
    local page, ns = open()
    ns.Loadouts.Rename(SAME)
    DaylightUIAsk.input:SetText("Raid 2")
    DaylightUI.Widgets.Answer(true)
    frame(3)
    has(label(page), "Raid 2")
    ns.Loadouts.Shared(SAME)
    T.eq(asking(), "loadoutBars")
    DaylightUI.Widgets.Answer(true)
    T.eq(last("SetUsesSharedActionBars")[2], true)
    ns.Loadouts.Shared(SAME)
    T.isnil(asking(), "its own bars back needs no question")
    T.eq(last("SetUsesSharedActionBars")[2], false)
    ns.Loadouts.Delete(SAME)
    T.eq(asking(), "loadoutDelete")
    DaylightUI.Widgets.Answer(true)
    frame(3)
    has(label(page), TALENT_FRAME_DROP_DOWN_DEFAULT or "Not saved")
end)

T.test("retail loadouts: straying from the starter build is asked once, and it ends with Apply", function()
    local _, ns = open({ starter = "on", nextStarter = 1, left = { 0, 2, 0 }, last = false })
    T.eq(ns.Loadouts.Selected(), TW.STARTER)
    local open1
    for _, n in pairs(ns.Talents.data.byID) do
        if not n.picks and ns.Spend.CanBuy(n, ns.Talents.data) then open1 = n break end
    end
    T.truthy(open1, "a talent to buy")
    T.eq(ns.Spend.Buy(open1, ns.Talents.data), "asked")
    T.eq(asking(), "starterBuild")
    T.falsy(ns.Spend.HasChanges())
    DaylightUI.Widgets.Answer(true)
    T.truthy(ns.Spend.HasChanges())
    T.eq(#TW.Calls("SetStarterBuildActive"), 0, "unflagging now would drop the point")
    T.truthy(ns.Spend.Apply({}))
    frame(30)
    T.eq(last("SetStarterBuildActive")[1], false)
    T.eq(C_ClassTalents.GetStarterBuildActive(), false)
end)

T.test("retail loadouts: Undo while leaving the starter build stays on it", function()
    local _, ns = open({ starter = "on", nextStarter = 1, left = { 0, 2, 0 }, last = false })
    for _, n in pairs(ns.Talents.data.byID) do
        if not n.picks and ns.Spend.CanBuy(n, ns.Talents.data) then ns.Spend.Buy(n, ns.Talents.data) break end
    end
    DaylightUI.Widgets.Answer(true)
    ns.Spend.Undo()
    T.eq(ns.Loadouts.Selected(), TW.STARTER)
end)

T.test("retail loadouts: the menu lists them, marks the one in use and greys the button mid-cast", function()
    local page, ns = open({ starter = "off" })
    local keys, values, current
    local was = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, k, v, c) keys, values, current = k, v, c end
    ns.Loadouts.Menu(page.builds)
    T.eq(values[keys[1]], "Raid"); T.eq(values[keys[2]], "Keys")
    T.eq(keys[3], TW.STARTER)
    T.eq(current, SAME)
    keys = nil
    ns.Loadouts.Load(OTHER)
    ns.Loadouts.Menu(page.builds)
    T.isnil(keys)
    DaylightUI.Widgets.OpenMenu = was
end)
