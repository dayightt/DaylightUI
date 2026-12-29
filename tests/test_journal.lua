local stub = require("stub")
local QW = require("questworld")

-- The quest journal over the world map's quest log panel (Journal.lua).
-- Uses the fake map and panel from questworld, with the tracker tests' quests.

local QUESTS = {
    QW.quest(1, "Princess Must Die!", { zone = "Elwynn Forest", level = 10, text = "A great sow named Princess...",
        objs = { { text = "Brass Collar: 0/1", have = 0, need = 1 } }, xp = 840,
        rewards = { { name = "Stonefield Wrap", icon = 1, count = 1, quality = 2, itemID = 101 } },
        choices = { { name = "Farmhand Gloves", icon = 2, count = 1, quality = 2, itemID = 102 } } }),
    QW.quest(2, "Kobold Candles", { zone = "Elwynn Forest", level = 7, complete = true, turnIn = "Return to William.",
        watched = false }),
    QW.quest(3, "Westfall Stew", { zone = "Westfall", level = 12,
        objs = { { text = "Okra: 1/3", have = 1, need = 3 }, { text = "Murloc Eye: 0/3", have = 0, need = 3 } },
        watched = false }),
}

local function load(spec, opts)
    opts = opts or {}
    opts.quests = true
    spec = spec or {}
    spec.quests = spec.quests or QUESTS
    spec.zone = spec.zone or "Elwynn Forest"
    spec.map = true
    local world = QW.world(spec)
    local before = opts.before
    opts.before = function() world(); if before then before() end end
    stub.Load(opts)
    return stub.quests.Journal, stub.quests
end

-- Open the map with its log (L) and let the frame-after refills run.
local function open(J)
    QW.ShowLog(true)
    stub.RunTimers()
    return J.frame
end

local function shown(list, kind)
    local out = {}
    for _, p in ipairs(list) do
        if p:IsShown() and (not kind or (kind == "quest" and p.quest) or (kind == "zone" and p.zone)) then out[#out + 1] = p end
    end
    return out
end

local function texts(rows, field)
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = r[field]:GetText() end
    return out
end

local function row(f, id)
    for _, p in ipairs(f.list.stack.pieces) do if p.quest and p.quest.id == id then return p end end
end

-- The footer's buttons, rightmost (the main one) first.
local function foot(f)
    local out = {}
    for _, b in ipairs(f.quest.footer.buttons) do if b:IsShown() then out[#out + 1] = b end end
    return out
end

T.test("journal: covers the game's panel, a level up, the game's pieces see-through", function()
    local J = load()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local f = open(J)
    T.truthy(f, "built")
    T.eq(f:GetParent(), J.holder, "in a holder of its own, outside the map")
    T.eq(select(2, f:GetPoint(1)), QuestMapFrame, "lying over the game's panel")
    T.eq(f:GetFrameStrata(), "HIGH")
    T.eq(f:GetFrameLevel(), J.LEVEL)
    T.eq(f:IsVisible(), true)
    T.eq(QuestMapFrame.QuestsFrame:GetAlpha(), 0, "the game's list under ours")
    T.eq(QuestMapFrame.Background:GetAlpha(), 0)
    T.eq(QuestMapFrame:IsShown(), true, "the game's panel itself never hidden")
    T.eq(f:IsMouseEnabled(), true, "clicks land on ours")
end)

-- A player's report: pressing M in a fight, "the game blocked
-- Button:SetPassThroughButtons()". The game shows the map, lays out its quest
-- panel and refreshes every pin in one call; the journal's scripts (and its
-- widgets') inside the map ran in the middle of it, so the refresh went on
-- tainted. Nothing of Daylight UI's may have a script inside the map: the journal
-- lives outside and follows the panel from hooks on the map itself.
T.test("journal: nothing of Daylight UI's runs inside the world map; the journal still follows its panel", function()
    local J = load(nil, { before = function() _G.UpdateUIPanelPositions = function() end end })
    local f = open(J)
    local inside = stub.AddonScriptsInside(WorldMapFrame, { "OnShow", "OnHide", "OnSizeChanged", "OnEnable", "OnDisable" })
    T.eq(#inside, 0, "Daylight UI code inside the world map: " .. table.concat(inside, ", "))
    T.eq(f:IsVisible(), true, "shown with the map")
    T.eq(f:GetFrameStrata(), QuestMapFrame:GetFrameStrata())
    T.truthy(#shown(f.list.stack.pieces, "quest") > 0, "its list filled")
    -- The map's side panel closed, then opened again (SetQuestLogPanelShown).
    QuestMapFrame:Hide(); UpdateUIPanelPositions(WorldMapFrame)
    T.eq(f:IsVisible(), false, "gone with the panel")
    QuestMapFrame:Show(); UpdateUIPanelPositions(WorldMapFrame)
    T.eq(f:IsVisible(), true, "back with it")
    -- The map fading as you move, and a bigger map: the journal fades and scales along.
    WorldMapFrame:SetAlpha(0.5)
    WorldMapFrame:SetScale(1.25)
    stub.RunOnUpdate(J.holder, 0.02)
    T.near(f:GetEffectiveAlpha(), QuestMapFrame:GetEffectiveAlpha(), 0.001, "fades with the map")
    T.near(f:GetEffectiveScale(), QuestMapFrame:GetEffectiveScale(), 0.001, "scales with the map")
    WorldMapFrame:SetAlpha(1); WorldMapFrame:SetScale(1)
    QW.ShowLog(false)
    T.eq(f:IsVisible(), false, "closed with the map")
    T.eq(J.holder:IsShown(), false, "its holder hidden: nothing runs while the map is shut")
    -- With the controller UI on it stays outside too.
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    QW.ShowLog(true)
    stub.RunTimers()
    T.eq(f:GetParent(), J.holder, "controller: still outside the map")
    T.eq(f:IsVisible(), true)
    QW.ShowLog(false)
    _G.GamepadMode, _G.InputUtil = nil, nil
    QW.ShowLog(true)
    stub.RunTimers()
    T.eq(f:GetParent(), J.holder, "mouse again: back in its holder")
    T.eq(f:IsVisible(), true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    _G.UpdateUIPanelPositions = nil
end)

-- A player's report: with OpenMap, its dungeon panel (Bosses, Quests, Loot) never
-- showed; the quest journal stayed on top. OpenMap docks that panel inside the
-- game's quest log, far above the log's own pieces, and shows or hides it from its
-- own side buttons. When the journal was the log's child it lay under it; from
-- its holder it has to step aside while such a panel covers the log.
T.test("journal: steps aside while another addon's panel covers the quest log", function()
    local J = load()
    local f = open(J)
    T.eq(J.holder:IsShown(), true)
    local side = CreateFrame("Frame", nil, QuestMapFrame)
    side:SetAllPoints(QuestMapFrame)
    side:SetSize(QuestMapFrame:GetSize())   -- the fake game lays out nothing
    side:SetFrameLevel(QuestMapFrame:GetFrameLevel() + 600)
    local before = #stub.tickers
    side:Show()
    stub.Advance(0.2)
    stub.RunOnUpdate(J.holder, 0.2)
    T.eq(J.holder:IsShown(), false, "the other panel shows, not the journal over it")
    -- Its own quests tab hides that panel again: the journal comes back. The
    -- holder is hidden now (no OnUpdate), so a slow ticker looks for that.
    side:Hide()
    stub.RunTickers()
    T.eq(J.holder:IsShown(), true, "back when the panel goes")
    T.eq(f:IsVisible(), true)
    local live = 0
    for i = before + 1, #stub.tickers do if not stub.tickers[i].cancelled then live = live + 1 end end
    T.truthy(#stub.tickers > before, "a ticker looked while the journal stood aside")
    T.eq(live, 0, "the ticker stops once the journal is back")
    -- A small button another addon puts in the log is no reason to step aside.
    local button = CreateFrame("Button", nil, QuestMapFrame)
    button:SetSize(24, 24)
    button:SetPoint("TOPLEFT", QuestMapFrame, "TOPLEFT")
    button:SetFrameLevel(QuestMapFrame:GetFrameLevel() + 900)
    button:Show()
    stub.Advance(0.2)
    stub.RunOnUpdate(J.holder, 0.2)
    T.eq(J.holder:IsShown(), true, "a small button leaves the journal shown")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's report (#275): with Shortest Path Forever, picking its Nearby
-- services tab in the quest log left the journal on top, and the panel under it
-- see-through. ForeverCore's shared quest log tabs (QuestLogTabs.Select) hide the
-- log's own content frames and show the addon's panel, a child of the log at its
-- level + 20, made before the map first opens; its tabs are the log's children too.
T.test("journal: steps aside for another addon's quest log tab, whose panel and tab stay visible", function()
    local J = load()
    local qm = QuestMapFrame
    qm.ContentFrames = { qm.QuestsFrame }
    local panel = CreateFrame("Frame", "ShortestPathForeverServicesPanel", qm)
    panel:SetAllPoints(qm)
    panel:SetFrameLevel(qm:GetFrameLevel() + 20)
    panel:Hide()
    local tab = CreateFrame("Button", "ShortestPathForeverServicesTab", qm)
    tab:SetSize(32, 32)
    local f = open(J)
    T.eq(J.holder:IsShown(), true)
    T.eq(qm.QuestsFrame:GetAlpha(), 0, "the game's own list still under the journal")
    T.eq(panel:GetAlpha(), 1, "another addon's panel is never made see-through")
    T.eq(tab:GetAlpha(), 1, "nor its tab")
    -- Its tab picked: the log's own frames hide, its panel shows.
    for _, c in ipairs(qm.ContentFrames) do c:Hide() end
    panel:Show()
    stub.RunOnUpdate(J.holder, 0.02)
    T.eq(J.holder:IsShown(), false, "the journal steps aside at once")
    T.eq(panel:IsVisible(), true)
    T.eq(panel:GetEffectiveAlpha(), 1, "the picked panel can be seen")
    -- The Quests tab again (QuestLogTabs.ShowQuests): the journal comes back.
    panel:Hide()
    qm.QuestsFrame:Show()
    stub.RunTickers()
    T.eq(J.holder:IsShown(), true, "back on the Quests tab")
    T.eq(f:IsVisible(), true)
    T.eq(qm.QuestsFrame:GetAlpha(), 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's report: with a map addon (Leatrix Maps) the quest list covered half
-- of the map's X. The map's border buttons stay clickable: the journal starts
-- below them when they overlap its top, and back up when they don't.
T.test("journal: never covers the map's X or its maximize button", function()
    local J = load()
    local border = CreateFrame("Frame", nil, WorldMapFrame)
    WorldMapFrame.BorderFrame = border
    local close = CreateFrame("Button", nil, border)
    border.CloseButton = close
    local function rect(fr, l, r, t, b)
        function fr:GetLeft() return l end
        function fr:GetRight() return r end
        function fr:GetTop() return t end
        function fr:GetBottom() return b end
    end
    rect(QuestMapFrame, 600, 930, 700, 200)
    rect(close, 900, 924, 712, 688)   -- straddles the log's top edge
    local f = open(J)
    stub.Advance(0.2)
    stub.RunOnUpdate(J.holder, 0.2)
    local _, rel, _, _, y = f:GetPoint(1)
    T.eq(rel, QuestMapFrame)
    T.near(y, -12, 0.01, "starts below the X")
    rect(close, 940, 964, 712, 688)   -- the map moved the X off the log
    stub.Advance(0.2)
    stub.RunOnUpdate(J.holder, 0.2)
    _, _, _, _, y = f:GetPoint(1)
    T.near(y, 0, 0.01, "back to the log's top")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: footer buttons sized by their words, Show on map never cut", function()
    local J = load()
    local f = open(J)
    f.quest.footer.frame:SetWidth(270)        -- the log panel's width less the edges
    row(f, 1):Click()
    local bs = f.quest.footer.buttons
    local map, share = bs[1], bs[3]
    T.eq(map.text:GetText(), "Show on map")
    T.truthy(map:GetWidth() - 8 >= map.text:GetStringWidth(), "the main button's words fit")
    T.truthy(map:GetWidth() > share:GetWidth(), "a long label gets more room than a short one")
    local sum = 0
    for _, b in ipairs(foot(f)) do sum = sum + b:GetWidth() end
    T.truthy(sum <= f.quest.footer.frame:GetWidth(), "the row still fits the page")
end)

-- A player's screenshot: Share read "Sha..." while its button had room for the
-- whole word. The text kept 4 px free on each side even in a squeezed row.
T.test("journal: footer words are whole whenever their button can hold them", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()
    local foot4 = f.quest.footer
    local words = 0
    for _, b in ipairs(foot(f)) do words = words + b.text:GetStringWidth() end
    -- From plenty of room down to 3 px beside each word.
    for pad = 20, 3, -1 do
        foot4.frame:SetWidth(words + 4 * pad + 3 * foot4.EQUAL_GAP)
        foot4:Set(foot4.last)
        for _, b in ipairs(foot(f)) do
            T.truthy(b.text:GetWidth() >= b.text:GetStringWidth(), b.text:GetText() .. " cut with " .. pad .. " px to spare")
            T.truthy(b.text:GetWidth() <= b:GetWidth(), b.text:GetText() .. " runs out of its button")
        end
    end
end)

-- The size slider moved the list only: an opened quest's page kept its own sizes.
T.test("journal: the quest page's text follows its own size, the list keeps its", function()
    local J = load()
    local f = open(J)
    local function Q(v) DaylightUI:Set("Quests", "journalPageSize", v); stub.RunTimers() end
    local function size(fs) return (select(2, fs:GetFont())) end
    local function page()
        local out = {}
        for _, p in ipairs(f.quest.stack.pieces) do
            if p:IsShown() then
                for _, key in ipairs({ "text", "name", "count" }) do
                    local fs = p[key]
                    local words = fs and fs.GetText and fs:GetText()
                    if type(words) == "string" and words ~= "" then out[words] = { size = size(fs), piece = p } end
                end
            end
        end
        return out
    end
    row(f, 1):Click()
    local base = page()
    local S = DaylightUI.Style.SIZE
    T.eq(base["Princess Must Die!"].size, S.head, "as it always was")
    T.eq(base["A great sow named Princess..."].size, S.body)
    T.eq(base["Brass Collar"].size, S.body)
    T.eq(base["Stonefield Wrap"].size, S.body)
    local listSize = size(row(f, 1).title)
    for _, v in ipairs({ 10, 18 }) do
        Q(v)
        local now = page()
        for words, was in pairs(base) do
            T.eq(now[words] and now[words].size, was.size + v - 13, words .. " at " .. v)
            T.truthy(now[words].piece:GetHeight() >= now[words].size, words .. " has room at " .. v)
        end
    end
    T.eq(size(row(f, 1).title), listSize, "the list is untouched")
    Q(13)
    local back = page()
    for words, was in pairs(base) do
        T.eq(back[words].size, was.size, words .. " back")
        T.eq(back[words].piece:GetHeight(), was.piece:GetHeight(), words .. " height back")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: quests by zone, the zone you're in first, with the log's count", function()
    local J = load({ zone = "Westfall" })
    local f = open(J)
    T.deq(texts(shown(f.list.stack.pieces, "zone"), "text"), { "WESTFALL", "ELWYNN FOREST" })
    T.deq(texts(shown(f.list.stack.pieces, "quest"), "title"), { "Westfall Stew", "Princess Must Die!", "Kobold Candles" })
    T.eq(f.list.count:GetText(), "3/25")
    T.eq(row(f, 2).prog:GetText(), "Ready")
    T.eq(row(f, 3).prog:GetText(), "1/6")
    T.eq(row(f, 1).dot:IsShown(), true, "a tracked quest wears the dot")
    T.eq(row(f, 3).dot:IsShown(), false)
end)

T.test("journal: a quest opens as its own page, and back", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()
    T.eq(f.quest:IsShown(), true)
    T.eq(f.list:IsShown(), false)
    local said = {}
    for _, p in ipairs(f.quest.stack.pieces) do if p.text and p:IsShown() then said[#said + 1] = p.text:GetText() end end
    T.truthy(table.concat(said, "|"):find("Princess Must Die!", 1, true), "its title")
    T.truthy(table.concat(said, "|"):find("A great sow", 1, true), "its story")
    T.truthy(table.concat(said, "|"):find("Brass Collar", 1, true), "its objective")
    local b = foot(f)
    T.eq(#b, 4)
    T.eq(b[1].spec.primary, true, "Show on map is the main button")
    f.quest.stack.pieces[1]:Click()   -- the back line
    T.eq(f.list:IsShown(), true)
    T.eq(f.quest:IsShown(), false)
end)

T.test("journal: a timed quest's page counts its time down, ready or not", function()
    local J = load({ quests = { QW.quest(1, "Antidote", { timer = 61, complete = true }) } })
    local f = open(J)
    row(f, 1):Click()
    local label = J.time.label
    T.eq(label:GetText(), "1:01 left")
    T.eq(label:IsVisible(), true)
    stub.Advance(2)
    J.TickTime()
    T.eq(label:GetText(), "0:59 left")
end)

T.test("journal: rewards are tiles, with the game's quest log tooltip", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()
    local tiles = {}
    for _, p in ipairs(f.quest.stack.pieces) do if p.spec and p.spec.name then tiles[#tiles + 1] = p end end
    T.deq({ tiles[1].spec.name, tiles[2].spec.name }, { "Stonefield Wrap", "Farmhand Gloves" })
    tiles[2].spec.tooltip(tiles[2])
    T.deq(QW.Calls("questItemTip"), { "choice:1:1" })
end)

-- A dungeon quest picked up far away isn't loaded in the client yet: its page
-- showed no item rewards and no experience until a /reload. The page asks the
-- server for it and fills in when it arrives, and so does an item that wasn't
-- in the item cache yet.
local function pageTexts(f)
    local names, text = {}, {}
    for _, p in ipairs(f.quest.stack.pieces) do
        if p.spec and p.spec.name then names[#names + 1] = p.spec.name end
        local fs = p.label or p.text
        if type(fs) == "table" and fs.GetText and fs:GetText() then text[#text + 1] = fs:GetText() end
    end
    return names, table.concat(text, " | ")
end

T.test("journal: a quest the client hasn't loaded fills in its rewards when it arrives", function()
    local quests = {
        QW.quest(1, "The Deadmines", { zone = "Westfall", level = 18, unloaded = true, xp = 2950,
            rewards = { { name = "Chausses of Westfall", icon = 1, count = 1, quality = 2, itemID = 201 } },
            choices = { { name = "Tunic of Westfall", icon = 2, count = 1, quality = 2, itemID = 202, uncached = true } } }),
    }
    local J = load({ quests = quests, zone = "Westfall" })
    local f = open(J)
    row(f, 1):Click()
    T.deq(QW.Calls("loadQuest"), { 1 })
    stub.RunTimers()
    local names, text = pageTexts(f)
    T.deq(names, { "Chausses of Westfall" })
    T.eq(text:find("2950 experience", 1, true) ~= nil, true)
    QW.state.quests[1].choices[1].uncached = nil
    stub.FireEvent("GET_ITEM_INFO_RECEIVED", 202, true)
    stub.RunTimers()
    names = pageTexts(f)
    T.deq(names, { "Chausses of Westfall", "Tunic of Westfall" })
end)

-- Ctrl-click a reward tries it on, Shift-click links it. Both used to do nothing:
-- the game's link call reads the log's selected quest, which the journal never
-- sets, so the link is built from the item instead.
T.test("journal: a held key on a reward hands the game its link", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()
    local tiles = {}
    for _, p in ipairs(f.quest.stack.pieces) do if p.spec and p.spec.name then tiles[#tiles + 1] = p end end
    local wasItem, wasClick, got = C_Item.GetItemInfo, _G.HandleModifiedItemClick, {}
    C_Item.GetItemInfo = function(id) return "item" .. id, "|Hitem:" .. id .. "::made|h[x]|h" end
    _G.HandleModifiedItemClick = function(link) got[#got + 1] = link; return true end
    C_QuestLog.SetSelectedQuest(3)
    tiles[1]:Click()
    C_QuestLog.SetSelectedQuest(1)
    tiles[2]:Click()
    C_Item.GetItemInfo, _G.HandleModifiedItemClick = wasItem, wasClick
    T.deq(got, { "|Hitem:101::made|h[x]|h", "|Hitem:102::log|h[Farmhand Gloves]|h" })
end)

T.test("journal: Track and Untrack, and the watch limit refuses", function()
    local J = load()
    local f = open(J)
    row(f, 3):Click()
    foot(f)[2]:Click()
    T.deq(QW.Calls("track"), { 3 })
    stub.RunTimers()
    row(f, 3)
    J.ShowList(); stub.RunTimers()
    T.eq(row(f, 3).dot:IsShown(), true, "tracked now")
    row(f, 1):Click()
    foot(f)[2]:Click()
    T.deq(QW.Calls("untrack"), { 1 })
end)

T.test("journal: Shift-click a quest tracks it (the game's log), the list stays", function()
    local J = load()
    local f = open(J)
    QW.state.shift = true
    row(f, 3):Click()
    T.deq(QW.Calls("track"), { 3 })
    T.eq(f.quest:IsShown(), false, "no quest page")
    T.eq(row(f, 3).dot:IsShown(), true, "its dot shows at once")
    row(f, 1):Click()
    T.deq(QW.Calls("untrack"), { 1 })
    QW.state.shift = nil
end)

T.test("journal: Abandon asks twice, then the game's own steps, the selection put back", function()
    local J = load()
    local f = open(J)
    QW.state.selected = 3
    row(f, 1):Click()
    local ab = foot(f)[4]
    ab:Click()
    T.deq(QW.Calls("abandon"), {}, "the first click only asks")
    T.deq(QW.Calls("sound"), {}, "the asking stays silent: the sound means it's gone")
    T.eq(ab.text:GetText(), "Abandon?", "our one ask (W.Confirm), in words that say what it asks")
    T.rgb({ ab.text:GetTextColor() }, DaylightUI.Style.INK.WARN, "W.Confirm's warn")
    stub.Advance(1)   -- past W.CONFIRM_GAP: a real second click, not a double-click
    foot(f)[4]:Click()
    T.deq(QW.Calls("abandon"), { 1 })
    T.deq(QW.Calls("sound"), { 846 }, "the game's own abandon sound")
    T.eq(QW.state.selected, 3, "the log's selection put back")
    stub.FireEvent("QUEST_REMOVED", 1)
    stub.RunTimers()
    T.eq(f.list:IsShown(), true, "back on the list")
    T.isnil(row(f, 1), "gone from it")
end)

-- The game's abandon popup names the items the quest takes away
-- (GetAbandonQuestItems, read after SetAbandonQuest). The journal's ask does too.
T.test("journal: Abandon on a quest holding items names them while it asks, the selection put back", function()
    local J = load()
    C_QuestLog.GetAbandonQuestItems = function()
        return QW.state.abandoning == 1 and { 101, 102, 103 } or nil
    end
    local names = { [101] = "Lunar Totem", [102] = "Old Rune" }
    local item = C_Item
    C_Item = setmetatable({ GetItemNameByID = function(id) return names[id] end }, { __index = item })
    local f = open(J)
    QW.state.selected = 3
    row(f, 1):Click()
    foot(f)[4]:Click()
    T.eq(J.warn:GetAlpha() > 0, true, "the card shows while it asks")
    T.truthy(J.warn.text:GetText():find("Lunar Totem, Old Rune", 1, true), "a name not known yet is left out, as the game does")
    T.eq(QW.state.selected, 3, "the log's selection put back")
    stub.Advance(4)
    stub.RunTimers()
    T.eq(foot(f)[4].text:GetText(), "Abandon", "the ask ran out")
    T.eq(J.warn:GetAlpha(), 0, "the card goes with it")
    -- A quest with no items of its own: the ask alone.
    J.ShowList(false)
    row(f, 3):Click()
    J.warn.text:SetText("")
    foot(f)[4]:Click()
    T.eq(foot(f)[4].text:GetText(), "Abandon?")
    T.eq(J.warn:GetAlpha(), 0, "nothing to warn about")
    C_Item = item
end)

-- A pending ask never carries over to the next quest's page, where one stray
-- click would drop the wrong quest.
T.test("journal: an Abandon still asking goes back to rest on another page", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()
    foot(f)[4]:Click()
    T.eq(foot(f)[4].text:GetText(), "Abandon?")
    J.ShowList()
    row(f, 3):Click()
    T.eq(J.frame.quest:IsShown(), true)
    T.eq(foot(f)[4].armed, false, "at rest on the new page")
    foot(f)[4]:Click()
    T.deq(QW.Calls("abandon"), {}, "one click there only asks")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The tracker's Abandon asks in its own box. The journal stays where it is and
-- goes back to the list only if that quest's page was open.
T.test("journal: the tracker's Abandon is a box; the journal stays put", function()
    local J, ns = load()
    local f = open(J)
    J.ShowQuest(3)
    ns.Clicks.Do("abandon", { id = 1, logIndex = 1, title = "Princess Must Die!" })
    T.eq(stub.Asked(), "abandonQuest")
    stub.Answer(true)
    T.deq(QW.Calls("abandon"), { 1 })
    T.eq(f.quest:IsShown(), true, "another quest's page stays")
    ns.Clicks.Do("abandon", { id = 3, logIndex = 2, title = "Westfall Stew" })
    stub.Answer(true)
    T.deq(QW.Calls("abandon"), { 1, 3 })
    T.eq(f.quest:IsShown(), false, "its own page goes back to the list")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: Share only in a group, by the quest's log index", function()
    local J = load()
    local f = open(J)
    row(f, 3):Click()
    T.eq(foot(f)[3].spec.off, true, "not in a group")
    foot(f)[3]:Click()
    T.deq(QW.Calls("share"), {})
    stub.SetGroup(true)
    J.ShowQuest(3)
    foot(f)[3]:Click()
    T.eq(#QW.Calls("share"), 1)
end)

T.test("journal: no Share in a fight, the game blocks it; back when the fight ends", function()
    local J = load()
    local f = open(J)
    stub.SetGroup(true)
    row(f, 3):Click()
    T.eq(foot(f)[3].spec.off, false, "out of combat it shares")
    stub.EnterCombat()
    stub.RunTimers()
    T.eq(foot(f)[3].spec.off, true, "a fight starting turns it off on the open page")
    foot(f)[3]:Click()
    T.deq(QW.Calls("shareBlocked"), {})
    local fake = { id = 3, logIndex = 3 }
    for _, k in ipairs((J.MenuKeys(fake))) do T.truthy(k ~= "share", "no Share in the menu") end
    -- A menu opened before the fight: its click never reaches the game.
    J.Do("share", fake)
    T.deq(QW.Calls("shareBlocked"), {}, "never tried in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(foot(f)[3].spec.off, false, "back after the fight")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a tagged quest's tag after its title and on its page", function()
    local quests = { QW.quest(1, "The Defias Brotherhood", { zone = "Westfall", elite = true }),
                     QW.quest(2, "Westfall Stew", { zone = "Westfall" }) }
    local J, ns = load({ quests = quests, zone = "Westfall" })
    local f = open(J)
    T.eq(row(f, 1).tag:IsShown(), true)
    T.eq(row(f, 1).tag.text:GetText(), string.upper(ELITE or "Elite"))
    T.eq(row(f, 2).tag:IsShown(), false)
    J.ShowQuest(1)
    local onPage
    for _, p in ipairs(f.quest.stack.pieces) do if p:IsShown() and p.tag and p.tag:IsShown() then onPage = p.tag end end
    T.truthy(onPage, "under the title")
    J.ShowQuest(2)
    local none = true
    for _, p in ipairs(f.quest.stack.pieces) do if p:IsShown() and p.tag and p.tag:IsShown() then none = false end end
    T.eq(none, true)
    DaylightUI:Set("Quests", "questTags", false)
    stub.RunTimers()
    J.ShowList()
    T.eq(row(f, 1).tag:IsShown(), false, "switched off")
end)

-- Never a ping of the quest's map pin: asked from addon code, the game builds its
-- ping pin tainted and keeps it, and every later map refresh that reaches it was
-- blocked in a fight ("the game blocked Frame:SetPassThroughButtons()",
-- DaylightUI_Quests, seen in game opening a shared map pin).
T.test("journal: Show on map turns the map out of combat, never pings the map's pins", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()   -- opening the page turns it once
    foot(f)[1]:Click()
    T.eq(#QW.Calls("map"), 2)
    T.deq(QW.Calls("ping"), {})
    stub.EnterCombat()
    foot(f)[1]:Click()
    T.eq(#QW.Calls("map"), 2, "the map isn't turned in a fight")
    T.deq(QW.Calls("ping"), {}, "nor pinged")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a zone folds, kept per character; a search shows every match", function()
    local J = load()
    local f = open(J)
    local zone = shown(f.list.stack.pieces, "zone")[1]
    zone:Click()
    T.deq(texts(shown(f.list.stack.pieces, "quest"), "title"), { "Westfall Stew" })
    T.eq(DaylightUI.DB.Character().journalFolds["Elwynn Forest"], true)
    f.list.search:SetText("candle")
    T.deq(texts(shown(f.list.stack.pieces, "quest"), "title"), { "Kobold Candles" }, "folded zones open for a search")
    f.list.search:SetText("")
    T.deq(texts(shown(f.list.stack.pieces, "quest"), "title"), { "Westfall Stew" })
end)

-- Where a region's left (0) or right (1) edge lies across the list page, from its
-- anchors (the fake game doesn't lay frames out). Texts measure by their words.
local function edgeX(region, page, side, width)
    if region == page then return side * width end
    local function across(point) return point:find("LEFT") and 0 or point:find("RIGHT") and 1 or 0.5 end
    local own = region.GetStringWidth and region:GetStringWidth() or region:GetWidth()
    local fallback
    for i = 1, region:GetNumPoints() do
        local point, rel, relPoint, ox = region:GetPoint(i)
        local s = across(point)
        local at = edgeX(rel or region:GetParent(), page, across(relPoint or point), width) + (ox or 0)
        if s == side then return at end
        fallback = fallback or (at + (side - s) * own)
    end
    return fallback
end

T.test("journal: the quest count never runs under the search box, whatever the font and count", function()
    local J = load()
    local f = open(J)
    -- A wide font (Poppins at a large text scale): about 13 px a letter.
    stub.measure = function(fs) local t = rawget(fs, "__text") or ""; return #t * 13, 16 end
    local ok, err = pcall(function()
        for _, text in ipairs({ "3/25", "25/40", "40/40" }) do
            f.list.count:SetText(text)
            local W = 330
            local searchRight = edgeX(f.list.search, f.list, 1, W)
            local countLeft = edgeX(f.list.count, f.list, 0, W)
            T.truthy(searchRight <= countLeft - 4, text .. ": search box ends at " .. searchRight
                .. ", the count starts at " .. countLeft)
            T.truthy(searchRight - edgeX(f.list.search, f.list, 0, W) > 150, text .. ": the search box keeps its room")
        end
    end)
    stub.measure = nil
    if not ok then error(err, 0) end
end)

T.test("journal: a ready quest keeps its level color, Ready says it", function()
    local J, ns = load({ zone = "Westfall" })
    local f = open(J)
    local function candles()
        for _, b in ipairs(shown(f.list.stack.pieces, "quest")) do
            if b.title:GetText() == "Kobold Candles" then return b end
        end
    end
    local b = candles()
    local lk = ns.Look.Get({ colors = DaylightUI:Get("Quests", "colors") })
    T.rgb({ b.title:GetTextColor() }, { ns.Look.LevelColor(lk, b.quest) }, "title in its level color")
    T.rgb({ b.prog:GetTextColor() }, { ns.Look.Color(lk, "ready") }, "Ready in the ready color")
    DaylightUI:Set("Quests", "journalProgress", false)
    b = candles()
    T.rgb({ b.title:GetTextColor() }, { ns.Look.Color(lk, "ready") }, "no Ready shown: the title says it")
end)

T.test("journal: the list follows the Map page's settings", function()
    local J = load({ zone = "Westfall" })
    local f = open(J)
    local Q = function(k, v) DaylightUI:Set("Quests", k, v) end

    Q("journalHereFirst", false)
    T.deq(texts(shown(f.list.stack.pieces, "zone"), "text"), { "ELWYNN FOREST", "WESTFALL" }, "the game's zone order")
    Q("journalZoneCaps", false)
    T.deq(texts(shown(f.list.stack.pieces, "zone"), "text"), { "Elwynn Forest", "Westfall" })

    Q("journalSort", "ready")
    T.deq(texts(shown(f.list.stack.pieces, "quest"), "title"), { "Kobold Candles", "Princess Must Die!", "Westfall Stew" })
    Q("journalSort", "watched")
    T.eq(row(f, 1).dot:IsShown(), true)

    Q("journalProgress", false)
    T.eq(row(f, 2).prog:GetText(), "", "no progress")
    Q("journalDots", false)
    T.eq(row(f, 1).dot:IsShown(), false, "no dot on a tracked quest")

    Q("journalLevels", false)
    local b = row(f, 1)
    T.eq(b.level:IsShown(), false)
    local function leftOn()
        for i = 1, 2 do
            local point, to = b.title:GetPoint(i)
            if point == "LEFT" then return to end
        end
    end
    T.eq(leftOn(), b, "the title takes the level's place")
    b:GetScript("OnMouseDown")(b)
    b:GetScript("OnMouseUp")(b)
    T.eq(leftOn(), b, "a press keeps it there")

    Q("journalTextSize", 18)
    Q("journalRowHeight", 18)
    T.eq(row(f, 1):GetHeight(), 24, "a row keeps room for its text")
    Q("journalTextSize", 13)
    Q("journalRowHeight", 30)
    T.eq(row(f, 1):GetHeight(), 30)

    Q("journalOpacity", 0.6)
    local _, _, _, a = f.bg:GetVertexColor()
    T.eq(a, 0.6)
end)

T.test("journal: switched off, the game's own panel comes back", function()
    local J = load()
    local f = open(J)
    DaylightUI:Set("Quests", "journal", false)
    stub.RunTimers()
    T.eq(f:IsShown(), false)
    T.eq(QuestMapFrame.QuestsFrame:GetAlpha(), 1, "the game's list back")
    DaylightUI:Set("Quests", "journal", true)
    stub.RunTimers()
    T.eq(f:IsVisible(), true)
    T.eq(QuestMapFrame.QuestsFrame:GetAlpha(), 0)
end)

T.test("journal: listens only while the map shows it, and reopens on the list", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()
    QW.ShowLog(false)
    T.eq(f:IsVisible(), false)
    T.eq(next(f.events.__events or {}) == nil, true, "no events while closed")
    QW.ShowLog(true)
    stub.RunTimers()
    T.eq(f.list:IsShown(), true, "back on the list, like the game's log")
end)

T.test("journal: a fight changes nothing that refuses it", function()
    local J = load()
    stub.EnterCombat()
    local f = open(J)
    row(f, 3):Click()
    foot(f)[2]:Click()
    foot(f)[4]:Click()
    foot(f)[4]:Click()
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a hovered or opened quest's area lights on the map, by a blob of our own", function()
    local J = load()
    local f = open(J)
    row(f, 3):GetScript("OnEnter")(row(f, 3))
    local blob = J.blob
    T.truthy(blob, "a blob frame of ours")
    T.eq(blob:GetObjectType(), "QuestPOIFrame")
    T.eq(blob:GetParent(), WorldMapFrame.ScrollContainer.Child, "over the map's canvas")
    T.eq(blob:GetFrameLevel(), 2007, "at the game's blob level")
    T.eq(blob:IsMouseEnabled(), false, "the map's clicks pass through")
    local drawn = {}
    blob.DrawBlob = function(_, id, on) drawn[#drawn + 1] = on and id or "off" end
    blob.DrawNone = function() drawn[#drawn + 1] = "none" end
    row(f, 3):GetScript("OnEnter")(row(f, 3))
    T.deq(drawn, { "none", 3 })
    row(f, 3):GetScript("OnLeave")(row(f, 3))
    T.deq(drawn, { "none", 3, "none" }, "gone when the mouse leaves")
    row(f, 1):Click()
    T.eq(drawn[#drawn], 1, "an open quest stays lit, like the game's log")
    f.quest.stack.pieces[1]:Click()
    T.eq(drawn[#drawn], "none", "back on the list: none")
    QW.state.mapType = 2    -- a continent: the game draws no blobs there
    row(f, 3):GetScript("OnEnter")(row(f, 3))
    T.eq(drawn[#drawn], "none")
    T.deq(QW.Calls("mapCode"), {}, "nothing of the map's own code ran")
    T.isnil(rawget(WorldMapFrame, "highlightedQuestID"))
    -- The client draws a blob at its own alpha, so it follows the map's fade
    -- (seen in game: the outline stayed while the map faded as you moved).
    local fill, border
    blob.SetFillAlpha = function(_, v) fill = v end
    blob.SetBorderAlpha = function(_, v) border = v end
    blob.dluiAlpha = nil
    WorldMapFrame:SetAlpha(0.5)
    blob:GetScript("OnUpdate")(blob, 0.016)
    T.eq(fill, 64, "half faded map: half the fill")
    T.eq(border, 96, "and half the outline")
    WorldMapFrame:SetAlpha(0)
    blob:GetScript("OnUpdate")(blob, 0.016)
    T.eq(fill, 0, "map faded out: the blob too")
    WorldMapFrame:SetAlpha(1)
    blob:GetScript("OnUpdate")(blob, 0.016)
    T.eq(fill, 128, "back with the map")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: the quest's map icon gets the game's ring, on a frame of our own over its pin", function()
    local J = load()
    local f = open(J)
    local pin
    for p in pairs(WorldMapFrame.pinPools.QuestPinTemplate.activeObjects) do if p.questID == 3 then pin = p end end
    row(f, 3):GetScript("OnEnter")(row(f, 3))
    local ring = J.ring
    T.truthy(ring, "a ring of ours")
    T.eq(ring:IsShown(), true)
    local point, rel = ring:GetPoint(1)
    T.eq(point, "CENTER"); T.eq(rel, pin, "over the quest's own pin")
    T.eq(ring:GetFrameLevel(), 2101, "just above it")
    T.eq(ring:IsMouseEnabled(), false, "the pin's clicks pass through")
    T.eq(pin.HighlightTexture:IsShown(), false, "nothing of the pin's own touched")
    row(f, 3):GetScript("OnLeave")(row(f, 3))
    T.eq(ring:IsShown(), false, "gone when the mouse leaves")
    row(f, 2):GetScript("OnEnter")(row(f, 2))
    T.eq(ring:IsShown(), false, "a quest with no pin on this map: no ring")
    T.deq(QW.Calls("mapCode"), {})
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: right-click a quest for the game's menu (track, focus, share, abandon); a zone tracks or untracks all", function()
    local J = load()
    local f = open(J)
    local keys = J.MenuKeys(row(f, 3).quest)
    T.deq(keys, { "map", "track", "focus", "abandon" }, "no Share outside a group")
    stub.SetGroup(true)
    T.deq((J.MenuKeys(row(f, 3).quest)), { "map", "track", "focus", "share", "abandon" })
    J.Do("track", row(f, 3).quest)
    T.deq(QW.Calls("track"), { 3 })
    -- Abandon from the menu: the quest's page, its Abandon already asking.
    J.Do("abandon", row(f, 1).quest)
    T.eq(f.quest:IsShown(), true)
    T.eq(foot(f)[4].text:GetText(), "Abandon?")
    T.deq(QW.Calls("abandon"), {}, "nothing dropped yet")
    -- A zone: untrack all, then track all.
    J.ShowList()
    stub.RunTimers()
    J.TrackZone("Elwynn Forest", false)
    T.deq(QW.Calls("untrack"), { 1 }, "only the tracked one")
    J.TrackZone("Elwynn Forest", true)
    T.eq(#QW.Calls("track"), 3, "both Elwynn quests tracked")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: its right-click menu closes with the map", function()
    local J = load()
    local f = open(J)
    J.Menu(row(f, 3).quest, row(f, 3))
    T.eq(DaylightUI.Widgets.menuOwner, row(f, 3), "open on the row")
    QW.ShowLog(false)
    T.isnil(DaylightUI.Widgets.menuOwner, "closed with the map")
    -- Someone else's menu stays.
    local other = CreateFrame("Button", nil, UIParent)
    QW.ShowLog(true); stub.RunTimers()
    DaylightUI.Widgets.OpenMenu(other, { "a" }, { a = "A" }, nil, function() end)
    QW.ShowLog(false)
    T.eq(DaylightUI.Widgets.menuOwner, other)
end)

-- Same as the game's log (QuestMapLogTitleButton_OnEnter): right of the panel,
-- or left of it when there's no room on the right.
T.test("journal: a hovered quest's tooltip sits right of the panel (left with no room), level with the row; off = at the mouse", function()
    local J = load()
    local f = open(J)
    local r = row(f, 3)
    local uiRight = UIParent.GetRight
    f.GetLeft, f.GetRight = function() return 1000 end, function() return 1300 end
    r.GetLeft, r.GetRight = function() return 1004 end, function() return 1290 end
    GameTooltip.GetWidth = function() return 250 end
    UIParent.GetRight = function() return 1920 end
    r:GetScript("OnEnter")(r)
    T.eq(GameTooltip.__anchor, "ANCHOR_NONE", "placed by us")
    local p, rel, rp, x, y = GameTooltip:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, r); T.eq(rp, "TOPRIGHT"); T.eq(y, 0, "level with the row")
    T.eq(x, 10 + J.TIP_GAP, "clear of the panel's right edge")
    r:GetScript("OnLeave")(r)
    UIParent.GetRight = function() return 1400 end
    r:GetScript("OnEnter")(r)
    p, rel, rp, x = GameTooltip:GetPoint(1)
    T.eq(p, "TOPRIGHT"); T.eq(rp, "TOPLEFT", "no room on the right: over the map")
    T.eq(x, -4 - J.TIP_GAP, "clear of the panel's left edge")
    r:GetScript("OnLeave")(r)
    -- The map scaled (the log rides on it), the tooltip at its own: measured on screen.
    local fScale, rScale, tScale = f.GetEffectiveScale, r.GetEffectiveScale, GameTooltip.GetEffectiveScale
    f.GetEffectiveScale = function() return 0.5 end
    r.GetEffectiveScale = function() return 0.5 end
    GameTooltip.GetEffectiveScale = function() return 1 end
    r:GetScript("OnEnter")(r)
    p, rel, rp, x = GameTooltip:GetPoint(1)
    T.eq(p, "TOPLEFT", "half-size map: plenty of room on the right")
    T.eq(x, 5 + J.TIP_GAP, "the 10 between row and panel edge is 5 on screen")
    r:GetScript("OnLeave")(r)
    UIParent.GetRight = function() return 1920 end
    f.GetEffectiveScale = function() return 1.5 end
    r.GetEffectiveScale = function() return 1.5 end
    r:GetScript("OnEnter")(r)
    p = GameTooltip:GetPoint(1)
    T.eq(p, "TOPRIGHT", "a big map reaches the screen's edge: left")
    r:GetScript("OnLeave")(r)
    f.GetEffectiveScale, r.GetEffectiveScale, GameTooltip.GetEffectiveScale = fScale, rScale, tScale
    UIParent.GetRight = uiRight
    DaylightUI:Set("Quests", "journalTipBeside", false)
    r:GetScript("OnEnter")(r)
    T.eq(GameTooltip.__anchor, "ANCHOR_CURSOR", "off: at the mouse")
    r:GetScript("OnLeave")(r)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a hovered quest shows its tooltip (objectives, the journal's clicks)", function()
    local J, ns = load()
    local f = open(J)
    local r = row(f, 3)
    r:GetScript("OnEnter")(r)
    T.eq(GameTooltip:IsShown(), true, "shown on hover")
    local text = table.concat(GameTooltip.lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.truthy(text:find("Westfall Stew", 1, true), "its title")
    T.truthy(text:find("Okra", 1, true), "its objectives")
    for _, h in ipairs(ns.Clicks.JOURNAL_HINTS) do
        T.truthy(text:find(h, 1, true), "the journal's click hint: " .. h)
    end
    T.falsy(text:find(ns.Clicks.HINTS[1], 1, true), "not the tracker's icon hint")
    r:GetScript("OnLeave")(r)
    T.eq(GameTooltip:IsShown(), false, "gone when the mouse leaves")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The other way round: a quest hovered on the map lights its row in the list.
-- The game's pin announces it through EventRegistry (QuestPinMixin:OnMouseEnter
-- and OnMouseLeave), so nothing on the map is called or written.
T.test("journal: hovering a quest's icon on the map lights its row", function()
    local J = load()
    DaylightUI.DB.General().motion = false   -- the light snaps
    local f = open(J)
    local pin
    for p in pairs(WorldMapFrame.pinPools.QuestPinTemplate.activeObjects) do if p.questID == 3 then pin = p end end
    EventRegistry:TriggerEvent("MapCanvas.QuestPin.OnEnter", pin, 3)
    stub.RunTimers()
    T.eq(row(f, 3).hi:IsShown(), true, "its row lit")
    T.eq(row(f, 1).hi:IsShown(), false, "the others not")
    -- A refill (a quest update while hovered) keeps it lit.
    J.Refresh(false)
    T.eq(row(f, 3).hi:IsShown(), true, "still lit after a refill")
    EventRegistry:TriggerEvent("MapCanvas.QuestPin.OnLeave", 3)
    stub.RunTimers()
    T.eq(row(f, 3).hi:IsShown(), false, "dark when the mouse leaves the icon")
    T.deq(QW.Calls("mapCode"), {})
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- With a controller the map "leaves" every quest pin it takes off
-- (MapCanvasMixin:UnregisterPin), and the game's list under the journal rebuilt
-- itself for each one: half a second per open and close with 19 pins.
T.test("journal: the game's hidden list stops rebuilding for the map's quest pins", function()
    local J = load()
    DaylightUI.DB.General().motion = false
    local f = open(J)
    for _ = 1, 19 do EventRegistry:TriggerEvent("MapCanvas.QuestPin.OnLeave", 3) end
    EventRegistry:TriggerEvent("MapCanvas.QuestPin.OnEnter", nil, 3)
    T.eq(QW.state.listRebuilds, 0, "the game's list, unseen under the journal, not rebuilt")
    -- The journal's own light on a hovered pin still works.
    local pin
    for p in pairs(WorldMapFrame.pinPools.QuestPinTemplate.activeObjects) do if p.questID == 3 then pin = p end end
    EventRegistry:TriggerEvent("MapCanvas.QuestPin.OnEnter", pin, 3)
    stub.RunTimers()
    T.eq(row(f, 3).hi:IsShown(), true, "its row lit")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a quest name under the mouse spotlights it on the map, the names stay", function()
    local J = load()
    DaylightUI.DB.General().motion = false   -- the list's lift snaps
    local f = open(J)
    local a = shown(f.list.stack.pieces, "quest")[1]
    local b = shown(f.list.stack.pieces, "quest")[2]
    local asked = {}
    stub.quests.Bridge.FocusIcons = function(id, dim, grow) asked[#asked + 1] = { id or "none", dim, grow } end
    a:GetScript("OnEnter")(a)
    T.deq(asked[1], { a.quest.id, 0.2, J.SPOT_GROW })
    T.eq(b:GetAlpha(), 1, "the other names stay")
    T.eq(b.title:GetAlpha(), 1)
    a:GetScript("OnLeave")(a)
    T.eq(asked[2][1], "none", "all back")
    DaylightUI:Set("Quests", "journalHoverIcons", false)
    stub.RunTimers()
    a:GetScript("OnEnter")(a)
    T.eq(asked[#asked][1], "none", "switched off")
    a:GetScript("OnLeave")(a)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a Questie icon under the mouse spotlights its quest, with the quest log off too", function()
    local J = load()
    local asked = {}
    stub.quests.Bridge.FocusIcons = function(id) asked[#asked + 1] = id or "none" end
    J.IconHover(140)
    J.IconHover(nil)
    T.deq(asked, { 140, "none" })
    local watching
    local watch = stub.quests.Bridge.WatchHover
    stub.quests.Bridge.WatchHover = function(fn) watching = fn; return watch(fn) end
    DaylightUI:Set("Quests", "journal", false)
    stub.RunTimers()
    T.eq(watching, J.IconHover, "the log's switch doesn't take the icons' away")
    DaylightUI:Set("Quests", "journalHoverIcons", false)
    stub.RunTimers()
    T.isnil(watching, "both off: Questie's own hover is back")
    stub.quests.Bridge.WatchHover = watch
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a quest hovered on the map further down the list glides into view", function()
    local many = {}
    for i = 1, 40 do many[i] = QW.quest(100 + i, "Quest " .. i, { zone = "Elwynn Forest", level = 10 }) end
    local J = load({ quests = many })
    DaylightUI.DB.General().motion = false   -- the glide snaps
    local f = open(J)
    local s = f.list.stack
    s.scroll:SetHeight(300)   -- (the fake game doesn't measure a frame from its anchors)
    T.eq(s:Scrolled(), 0, "at the top")
    J.MapHover({ 140 })
    stub.RunTimers()
    T.eq(row(f, 140).hi:IsShown(), true)
    local top = row(f, 140).stackY
    T.truthy(s:Scrolled() > 0, "scrolled toward it")
    T.truthy(s:Scrolled() <= top and s:Scrolled() + s.scroll:GetHeight() >= top + DaylightUI:Get("Quests", "journalRowHeight"), "the row in view")
    -- Hovering one already in view moves nothing.
    local at = s:Scrolled()
    J.MapHover({ 139 })
    stub.RunTimers()
    T.eq(s:Scrolled(), at, "already in view: the list stays")
    J.MapHover(nil)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The tracker's click, with the map opening either inside the call or a frame
-- later, as the client's may.
local function mapOpens(later)
    C_Map.OpenWorldMap = function()
        if later then C_Timer.After(0, function() QW.ShowLog(true) end) else QW.ShowLog(true) end
    end
end

for _, later in ipairs({ false, true }) do
    T.test("journal: a tracker click opens on that quest's page, map opening " .. (later and "a frame later" or "at once"), function()
        local J, ns = load()
        local f = J.frame
        mapOpens(later)
        ns.Clicks.Do("map", { id = 3 })
        stub.RunTimers()
        T.eq(f.quest:IsShown(), true, "the quest's page")
        T.eq(f.list:IsShown(), false)
        T.eq(f.quest.stack.pieces[1] ~= nil, true, "filled")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("journal: a tracker click turns an open journal to that quest, again keeps the page", function()
    local J, ns = load()
    local f = open(J)
    T.eq(f.list:IsShown(), true)
    ns.Clicks.Do("map", { id = 1 })
    T.eq(f.quest:IsShown(), true, "from the list")
    ns.Clicks.Do("map", { id = 3 })
    stub.RunTimers()
    T.eq(f.quest:IsShown(), true, "from another quest's page")
    J.ShowList()
    ns.Clicks.Do("turnin", { id = 3 })
    T.eq(f.quest:IsShown(), true, "the hand-in on the map too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: opened by hand it stays on the list; the ask doesn't wait for a later opening", function()
    local J, ns = load()
    local f = open(J)
    T.eq(f.list:IsShown(), true, "a plain opening: the list")
    QW.ShowLog(false)
    -- The map opens with the log folded: nothing shows the page.
    C_Map.OpenWorldMap = function() end
    ns.Clicks.Do("map", { id = 3 })
    stub.Advance(J.WANT_WAIT + 1)
    QW.ShowLog(true); stub.RunTimers()
    T.eq(f.list:IsShown(), true, "long after: the list")
    T.eq(f.quest:IsShown(), false)
end)

T.test("journal: a quest the log doesn't list opens the list; a fight only refuses", function()
    local J, ns = load()
    local f = J.frame
    mapOpens(false)
    ns.Clicks.Do("map", { id = 999 })
    stub.RunTimers()
    T.eq(f.list:IsShown(), true, "not in the journal")
    QW.ShowLog(false)
    stub.EnterCombat()
    ns.Clicks.Do("map", { id = 3 })
    T.eq(WorldMapFrame:IsShown(), false, "no map in a fight")
    stub.LeaveCombat()
    QW.ShowLog(true); stub.RunTimers()
    T.eq(f.list:IsShown(), true, "the refused click left nothing behind")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal: a mark on the row says how many of your party are on it, and follows them", function()
    local quests = { QW.quest(1, "Princess Must Die!", { onParty = { "party1", "party2" } }), QW.quest(2, "Kobold Candles") }
    local J = load({ quests = quests, partySize = 2 })
    local f = open(J)
    local b = row(f, 1)
    T.eq(b.party:IsShown(), true)
    T.eq(b.party.count:GetText(), "2")
    T.eq(row(f, 2).party:IsShown(), false, "nobody else on it")
    T.eq(b.party:IsMouseEnabled() == true, false, "the row keeps its clicks")
    -- one of them hands it in: the journal hears of it, the row eases to the new count
    QW.state.quests[1].onParty = { "party2" }
    stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party1")
    stub.RunTimers()
    T.eq(row(f, 1).party.count:GetText(), "1")
    QW.state.quests[1].onParty = nil
    stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party2")
    stub.RunTimers()
    T.eq(row(f, 1).party:IsShown(), false, "gone, after its fade")
    QW.state.quests[1].onParty = { "party1" }
    DaylightUI:Set("Quests", "questParty", false)
    stub.RunTimers()
    T.eq(row(f, 1).party:IsShown(), false, "switched off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game sends QUEST_WATCH_LIST_CHANGED inside AddQuestWatch and
-- RemoveQuestWatch (a SynchronousEvent in its docs). The open map answers it by
-- rebuilding its quest pins and refreshing its controller buttons
-- (QuestDataProvider.lua and QuestMapFrame.lua OnEvent), all of it as part of
-- whoever made the call: the pins' SetPassThroughButtons is then blocked in a
-- fight, and the controller's bindings stay tainted until a reload.
T.test("tracking a quest from the journal or the tracker never rebuilds the game's open map inside the click", function()
    local J, quests = load()
    local f = open(J)
    local event, clicking, inside, heard = "QUEST_WATCH_LIST_CHANGED", false, {}, {}
    local ours = 0
    for _, name in ipairs({ "WorldMapFrame", "QuestMapFrame" }) do
        local frame = _G[name]
        local was = frame:GetScript("OnEvent")
        frame:RegisterEvent(event)
        frame:SetScript("OnEvent", function(self, e, ...)
            if e == event then
                heard[name] = (heard[name] or 0) + 1
                if clicking then inside[#inside + 1] = name end
            end
            if was then return was(self, e, ...) end
        end)
    end
    DaylightUI.RegisterEvent(event, function() ours = ours + 1 end)
    local add, remove = C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch
    local fail
    C_QuestLog.AddQuestWatch = function(id) add(id); stub.FireEvent(event, id, true) end
    C_QuestLog.RemoveQuestWatch = function(id)
        remove(id)
        stub.FireEvent(event, id, false)
        if fail then error("refused") end
    end
    local function click(what, fn, ...)
        local before = ours
        clicking = true
        fn(...)
        clicking = false
        T.eq(table.concat(inside, ", "), "", what .. ": the game's map ran inside the click")
        T.truthy(ours > before, what .. ": Daylight UI's own lists still hear it")
        for _, name in ipairs({ "WorldMapFrame", "QuestMapFrame" }) do
            T.eq(_G[name]:IsEventRegistered(event), true, what .. ": " .. name .. " listens again")
        end
        stub.RunTimers()
    end
    local q = row(f, 3).quest
    q.watched = true
    click("journal, stop tracking", J.Track, q)
    click("journal, track", J.Track, q)
    local zone = shown(f.list.stack.pieces, "zone")[1].zone
    zone = type(zone) == "table" and zone.name or zone
    click("journal, untrack a zone", J.TrackZone, zone, false)
    click("journal, track a zone", J.TrackZone, zone, true)
    click("tracker, stop tracking", quests.Clicks.Do, "untrack", { id = 3 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    -- A watch change of the game's own still reaches its map.
    stub.FireEvent(event, 3, true)
    T.eq(heard.WorldMapFrame, 1)
    T.eq(heard.QuestMapFrame, 1)
    -- The game refusing the call must not leave its map deaf.
    fail = true
    clicking = true
    quests.Clicks.Do("untrack", { id = 3 })
    clicking = false
    T.eq(WorldMapFrame:IsEventRegistered(event), true, "listens again after an error")
    T.eq(#stub.errors, 1, "the error is reported, not swallowed")
    stub.errors = {}
    C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch = add, remove
end)

T.test("journal on a controller: X tracks or untracks the quest on the row or page, B on a page goes back", function()
    local function padOn()
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    end
    local J = load(nil, { before = padOn })
    local at
    _G.SmartNavigation = { GetCurrentButton = function() return at end }
    local f = open(J)
    T.eq(DaylightUI.Pad.taken, f, "the journal takes the buttons while it shows")
    at = row(f, 3)
    stub.RunTimers()
    T.truthy(stub.overrides.PAD3, "X on a quest row")
    local asked
    local add, remove = C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch
    C_QuestLog.AddQuestWatch = function(id) asked = "track " .. id end
    C_QuestLog.RemoveQuestWatch = function(id) asked = "untrack " .. id end
    local was = at.quest.watched == true
    _G[stub.overrides.PAD3.click]:Click()
    T.eq(asked, (was and "untrack " or "track ") .. 3, "one press, no walk to the footer")
    C_QuestLog.AddQuestWatch, C_QuestLog.RemoveQuestWatch = add, remove
    at = row(f, 1)
    at:Click()   -- its page
    at = nil
    stub.RunTimers()
    T.truthy(stub.overrides.PAD3, "X anywhere on the quest's page")
    T.truthy(stub.overrides.PAD2, "B goes back to the list")
    _G[stub.overrides.PAD2.click]:Click()
    T.eq(f.list:IsShown(), true)
    stub.RunTimers()
    T.eq(stub.overrides.PAD2, nil, "on the list B is the map's again")
    QW.ShowLog(false)
    stub.RunTimers()
    T.eq(DaylightUI.Pad.taken, nil, "given back with the log")
    _G.GamepadMode, _G.InputUtil, _G.SmartNavigation = nil, nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Players' reports: after closing the map with a controller the game refused its
-- own buttons (SetPreferredGamepadInteractTarget) until a reload. Two ways in: the
-- journal's scripts ran inside the game's opening and closing of the map, and a map
-- turned from addon code rebuilds the map's controller footer in that call.
local Nav = require("fake_smartnav")
local function padMap(spec)
    local J, quests = load(spec, { before = function() Nav.Install(); Nav.Map(WorldMapFrame) end })
    if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide() end
    WorldMapFrame:SetSize(1000, 600)
    WorldMapFrame:SetPoint("CENTER", UIParent, "CENTER")
    QuestMapFrame:SetPoint("RIGHT", WorldMapFrame, "RIGHT")
    Nav.Wait(0.2)
    Nav.OpenMap(WorldMapFrame, QuestMapFrame)
    Nav.Wait(0.4)
    return J, J.frame, quests
end
local function onQuest(id)
    local at = Nav.Current()
    return type(at) == "table" and at.quest and at.quest.id == id
end
local function walk(dir, id)
    for _ = 1, 12 do
        if onQuest(id) then return true end
        Nav.Press(dir); Nav.Wait(0.2)
    end
    return onQuest(id)
end

T.test("controller: nothing of Daylight UI's runs inside the world map, and it never joins the game's window list", function()
    local J, f = padMap()
    T.eq(f:GetParent(), J.holder, "outside the map, as with a mouse")
    T.eq(f:IsVisible(), true)
    row(f, 1):Click(); Nav.Wait(0.3)
    local inside = stub.AddonScriptsInside(WorldMapFrame, { "OnShow", "OnHide", "OnSizeChanged", "OnEnable", "OnDisable" })
    T.eq(#inside, 0, "Daylight UI code inside the world map: " .. table.concat(inside, ", "))
    for _, w in ipairs(Nav.manager.shown) do T.truthy(w ~= f, "never listed as a window of its own") end
    Nav.CloseMap(WorldMapFrame); Nav.Wait(0.2)
    T.eq(f:IsVisible(), false, "gone with the map")
    T.eq(stub.overrides.PAD2, nil, "B is the game's again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("controller: the D-pad walks the whole journal, left is the map, right comes back to the same quest", function()
    local J, f = padMap()
    T.truthy(Nav.Current(), "the D-pad starts on the list")
    T.truthy(walk("DOWN", 3), "down to the last quest")
    T.truthy(walk("UP", 1) or walk("UP", 2), "and up again")
    T.truthy(walk("UP", 1) or walk("DOWN", 1), "every quest is reached")
    Nav.Press("LEFT"); Nav.Wait(0.4)
    T.eq(WorldMapFrame:IsMapFocused(), true, "one press to the map")
    T.isnil(Nav.Current(), "the list leaves the D-pad to the map")
    Nav.Press("RIGHT"); Nav.Wait(0.4)
    T.truthy(onQuest(1), "one press back, on the quest it left")
    Nav.Press("A"); Nav.Wait(0.4)
    T.eq(J.S.page, "quest", "A opens it")
    local bs = f.quest.footer.buttons
    for _ = 1, 15 do
        if Nav.Current() == bs[1] or Nav.Current() == bs[2] or Nav.Current() == bs[3] or Nav.Current() == bs[4] then break end
        Nav.Press("DOWN"); Nav.Wait(0.2)
    end
    T.truthy(f.quest.footer:Beside(Nav.Current(), 1) or f.quest.footer:Beside(Nav.Current(), -1), "down to its buttons")
    for _ = 1, 4 do Nav.Press("RIGHT"); Nav.Wait(0.2) end
    T.eq(Nav.Current(), bs[4], "right to the last one")
    Nav.Press("B"); Nav.Wait(0.4)
    T.eq(J.S.page, "list", "B goes back to the list")
    T.truthy(Nav.Current() and Nav.Current():IsVisible(), "with the D-pad on it")
    Nav.Press("B"); Nav.Wait(0.4)
    T.eq(WorldMapFrame:IsShown(), false, "and B closes the map, by the game")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("controller: a long list scrolls along, and a scroll with the stick takes the D-pad with it", function()
    local many = {}
    for i = 1, 30 do many[i] = QW.quest(i, "Quest " .. i, { zone = "Elwynn Forest", level = 10 }) end
    local _, f = padMap({ quests = many })
    for _ = 1, 40 do Nav.Press("DOWN"); Nav.Wait(0.3); T.truthy(Nav.InView(Nav.Current()), "in view") end
    T.truthy(f.list.stack:Scrolled() > 0, "scrolled down")
    f.list.stack.scroll:SetVerticalScroll(0)
    Nav.Wait(0.5)
    T.truthy(Nav.InView(Nav.Current()), "still on a row in view")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("controller: Daylight UI never opens or turns the map; a tracked quest's click shows its details", function()
    local J, f, quests = padMap()
    row(f, 1):Click(); Nav.Wait(0.3)
    J.ShowQuest(3); J.ShowList()
    T.falsy(table.concat((J.MenuKeys(QUESTS[1])), " "):find("map", 1, true), "no Show on map in the journal's menu")
    Nav.CloseMap(WorldMapFrame); Nav.Wait(0.3)
    local q = J.Read and QUESTS[1]
    quests.Clicks.Do("map", q)
    Nav.Wait(0.3)
    T.truthy(quests.Details.card and quests.Details.card:IsShown(), "the quest's details")
    T.eq(quests.Details.card.questID, 1)
    T.falsy(table.concat(quests.Clicks.MenuKeys(q), " "):find("map", 1, true), "no Show on map in the tracker's menu")
    T.truthy(table.concat(quests.Clicks.Hints(), " "):find(quests.Clicks.ACTION_WORDS.details, 1, true), "the hint says so")
    T.deq(QW.Calls("map"), {}, "the map was never turned from addon code")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game listens to the button the D-pad stands on: switching it on or off
-- refreshes the map's controller footer inside addon code.
T.test("controller: a footer button going off under the D-pad only looks off", function()
    stub.SetGroup(true)
    local J, f = padMap()
    row(f, 3):Click(); Nav.Wait(0.3)
    stub.SetGroup(false)
    J.Refresh(false); Nav.Wait(0.2)
    local share = f.quest.footer.buttons[3]
    T.eq(share.off, true, "looks off")
    T.eq(share:IsEnabled(), true, "never switched off for the game")
    local n = #QW.Calls("share")
    share:Click()
    T.eq(#QW.Calls("share"), n, "and does nothing")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game points the right stick at its own quest list, which the journal
-- covers: on a quest's page the stick didn't scroll its text.
T.test("journal on a controller: the right stick scrolls the journal's page in view, also after the game set its own", function()
    local function padOn()
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    end
    local J = load(nil, { before = padOn })
    local map, gameList = CreateFrame("Frame"), CreateFrame("ScrollFrame")
    local nav = { activeInfo = { frame = map, currentScrollFrame = gameList } }
    function nav:GetCurrentButton() return nil end
    function nav:SetScrollFrameForFrame(frame, scroll)
        if frame == self.activeInfo.frame then self.activeInfo.currentScrollFrame = scroll end
    end
    _G.SmartNavigation = nav
    local f = open(J)
    stub.RunTimers()
    T.eq(nav.activeInfo.currentScrollFrame, f.list.stack.scroll, "the list")
    row(f, 1):Click()   -- its page
    nav.activeInfo.currentScrollFrame = gameList   -- the game's own, set again
    stub.RunTimers()
    T.eq(nav.activeInfo.currentScrollFrame, f.quest.stack.scroll, "the quest's page")
    QW.ShowLog(false)
    stub.RunTimers()
    _G.GamepadMode, _G.InputUtil, _G.SmartNavigation = nil, nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The map's own Y in its quest log opens its header menu on whatever button the
-- D-pad stands on (WorldMapMixin:OpenQuestOptions), and on Daylight UI's zone
-- heading that menu had no zone: Track all and Untrack all did nothing.
T.test("journal on a controller: Y on a zone heading opens its Track all / Untrack all menu", function()
    local function padOn()
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end,
            HandlePopupShown = function() end, HandlePopupHide = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    end
    local J = load(nil, { before = padOn })
    local at
    _G.SmartNavigation = { GetCurrentButton = function() return at end }
    local f = open(J)
    for _, p in ipairs(f.list.stack.pieces) do
        if p.zone == "Elwynn Forest" and not p.quest then at = p end
    end
    T.truthy(at, "the zone's heading")
    stub.RunTimers()
    T.truthy(stub.overrides.PAD4, "Y on a zone heading is Daylight UI's")
    _G[stub.overrides.PAD4.click]:Click()
    T.eq(DaylightUI.Widgets.menuOwner, at, "the zone menu, on the heading")
    QW.ShowLog(false)
    stub.RunTimers()
    _G.GamepadMode, _G.InputUtil, _G.SmartNavigation = nil, nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's rule, taught here: in its quest log the world map's controller
-- footer binds D-pad left to "World Map" (Blizzard_WorldMap.lua, questLogFooter's
-- focusMap, GAMEPAD_DPAD_LEFT), so its cursor never moves left inside the panel.
-- The footer row runs left to right, so its leftmost button, Show on map, could
-- not be reached from the buttons beside it.
T.test("journal on a controller: D-pad left walks the footer to Show on map, then the map has it", function()
    local function padOn()
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    end
    local J = load(nil, { before = padOn })
    local at
    local function focusMap() at = "map" end
    _G.SmartNavigation = {
        GetCurrentButton = function() return type(at) == "table" and at or nil end,
        GetActiveFrame = function() return WorldMapFrame end,
        SetTargetButtonForFrame = function(_, frame, b) if frame == WorldMapFrame then at = b end end,
    }
    local f = open(J)
    row(f, 1):Click()   -- its page
    stub.RunTimers()
    local bs = f.quest.footer.buttons
    local function left()
        local o = stub.overrides.PADDLEFT
        if o and o.click and _G[o.click] then _G[o.click]:Click() else focusMap() end
        stub.RunTimers()
    end
    at = bs[4]   -- Abandon, the right corner
    stub.RunTimers()
    left()
    T.eq(at, bs[3], "Abandon to Share")
    left()
    T.eq(at, bs[2], "Share to Untrack")
    left()
    T.eq(at, bs[1], "Untrack to Show on map")
    T.truthy(bs[1].spec.primary, "the main button in the left corner")
    left()
    T.eq(at, "map", "from the left end D-pad left is the map's again, as in the game's own log")
    at = row(f, 1)
    QW.ShowLog(false)
    stub.RunTimers()
    T.eq(stub.overrides.PADDLEFT, nil, "nothing left bound once the log closes")
    _G.GamepadMode, _G.InputUtil, _G.SmartNavigation = nil, nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("journal on a controller: the game's see-through pieces under it are skipped by the D-pad, and given back", function()
    local marked = {}
    local J = load(nil, { before = function()
        _G.SmartNavigation_MarkFrameIgnored = function(o) marked[o] = true end
        _G.SmartNavigation_ClearIgnoreStatus = function(o) marked[o] = nil end
    end })
    local f = open(J)
    local qm = J.Panel()
    local any = 0
    for _, c in ipairs({ qm:GetChildren() }) do
        if c ~= f then T.truthy(marked[c], "a game piece under the journal"); any = any + 1 end
    end
    T.truthy(any > 0)
    T.falsy(marked[f], "never the journal itself")
    J.Veil(false)
    -- The journal's own X and scroll bars stay marked: they are never stops.
    for _, c in ipairs({ qm:GetChildren() }) do
        if c ~= f then T.isnil(marked[c], "switched off: the game's pieces are stops again") end
    end
    _G.SmartNavigation_MarkFrameIgnored, _G.SmartNavigation_ClearIgnoreStatus = nil, nil
end)

-- The game's rule, taught here: with the controller on, a frame created in a
-- fight under a window its controller code manages (the world map) makes that
-- code rescan the window, and the rescan is refused. Moving a frame in with
-- SetParent doesn't rescan.
T.test("journal on a controller: lighting a quest in a fight builds the ring and area without a refused rescan", function()
    local function padOn()
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    end
    local J = load(nil, { before = padOn })
    local f = open(J)
    local refused = 0
    local create = _G.CreateFrame
    local function underMap(parent)
        while parent do
            if parent == WorldMapFrame then return true end
            parent = parent.GetParent and parent:GetParent()
        end
        return false
    end
    _G.CreateFrame = function(kind, name, parent, ...)
        if InCombatLockdown() and underMap(parent) then refused = refused + 1 end
        return create(kind, name, parent, ...)
    end
    stub.EnterCombat()
    row(f, 3):GetScript("OnEnter")(row(f, 3))   -- the first quest lit, in the fight
    _G.CreateFrame = create
    T.truthy(J.ring, "a ring, even in a fight")
    T.eq(J.ring:IsShown(), true)
    T.eq(underMap(J.ring:GetParent()), true, "on the map's canvas")
    if not J.noBlob then
        T.truthy(J.blob, "and the quest's area")
        T.eq(underMap(J.blob:GetParent()), true)
    end
    T.eq(refused, 0, "nothing created under the map in the fight")
    stub.LeaveCombat()
    row(f, 3):GetScript("OnLeave")(row(f, 3))
    _G.GamepadMode, _G.InputUtil = nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)


-- Game-behavior audit (QuestMapFrame.lua).

-- QuestMapQuestOptions_ShareQuest plays the log's open sound.
T.test("journal: Share plays the game's sound", function()
    local J = load()
    local f = open(J)
    stub.SetGroup(true)
    row(f, 3):Click()
    foot(f)[3]:Click()
    T.eq(#QW.Calls("share"), 1)
    T.truthy(#QW.Calls("sound") > 0 and QW.Calls("sound")[#QW.Calls("sound")] == SOUNDKIT.IG_QUEST_LOG_OPEN, "IG_QUEST_LOG_OPEN")
end)

-- QuestMapFrame_ShowQuestDetails turns the map to the quest (the game also pings it);
-- going back puts the map where it was (returnMapID).
T.test("journal: opening a quest turns the map to it, going back returns it", function()
    local J = load()
    local f = open(J)
    T.eq(WorldMapFrame:GetMapID(), 37)
    row(f, 1):Click()
    T.deq(QW.Calls("map"), { 52 }, "the quest's map")
    T.deq(QW.Calls("ping"), {}, "its pin never pinged from here")
    J.ShowQuest(3)   -- another quest from its page: the map it came from stays the way back
    J.ShowList()
    T.eq(QW.Calls("map")[#QW.Calls("map")], 37, "back where it was")
    -- In a fight the map can't be turned: only the ping.
    stub.EnterCombat()
    local n = #QW.Calls("map")
    row(f, 1):Click()
    T.eq(#QW.Calls("map"), n, "no turn in a fight")
    J.ShowList()
    T.eq(#QW.Calls("map"), n, "nor back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- QuestMapFrame_UpdateSuperTrackedQuest: picking another quest as the focus (its
-- map pin) while a page is open leaves that page. Daylight UI's journal opens the
-- newly focused quest's page.
T.test("journal: focusing another quest while a page is open turns to its page", function()
    local J = load()
    local f = open(J)
    row(f, 1):Click()
    C_SuperTrack.SetSuperTrackedQuestID(3)
    stub.FireEvent("SUPER_TRACKING_CHANGED"); stub.RunTimers()
    T.eq(f.quest:IsShown(), true)
    T.eq(J.S.quest, 3, "its page")
    C_SuperTrack.SetSuperTrackedQuestID(0)
    stub.FireEvent("SUPER_TRACKING_CHANGED"); stub.RunTimers()
    T.eq(J.S.quest, 3, "clearing the focus leaves the page alone")
    J.ShowList()
    C_SuperTrack.SetSuperTrackedQuestID(1)
    stub.FireEvent("SUPER_TRACKING_CHANGED"); stub.RunTimers()
    T.eq(f.quest:IsShown(), false, "on the list nothing opens")
end)

T.test("journal: a zone opening lifts its quests in, the chevron turns, the zones below glide", function()
    local J = load()
    local f = open(J)
    local zone = shown(f.list.stack.pieces, "zone")[1]
    zone:Click()   -- folded
    local Feel = DaylightUI.Win.Feel
    for _ = 1, 40 do
        if Feel.Driver() then stub.RunOnUpdate(Feel.Driver(), 0.02) end
        if DaylightUI.Motion.Driver() then stub.RunOnUpdate(DaylightUI.Motion.Driver(), 0.02) end
    end
    zone = shown(f.list.stack.pieces, "zone")[1]
    zone:Click()   -- open again
    local quests = shown(f.list.stack.pieces, "quest")
    local fresh = 0
    for _, q in ipairs(quests) do if q:GetAlpha() == 0 and Feel.Moving(q) then fresh = fresh + 1 end end
    T.truthy(fresh > 0, "the zone's quests lift in")
    T.truthy(zone.chevKey and zone.chevAt == 0, "the chevron turns back open")
    local zones = shown(f.list.stack.pieces, "zone")
    T.truthy(#zones < 2 or zones[2].glideKey ~= nil, "the next zone glides to its spot")
end)

-- In a dungeon the party's quest updates come many times a second. Each one
-- rebuilt the rows under the mouse, so a click on a quest, Track or Back never
-- landed. A log event with nothing new leaves the page alone.
T.test("journal: quest log events with nothing new leave the rows under the mouse alone", function()
    local J = load()
    local f = open(J)
    local s = f.list.stack
    local begins = 0
    local real = s.Begin
    s.Begin = function(self, ...) begins = begins + 1; return real(self, ...) end
    local before = row(f, 1)
    for _ = 1, 20 do
        stub.FireEvent("QUEST_LOG_UPDATE")
        stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party1")
        stub.RunTimers()
    end
    T.eq(begins, 0, "no rebuild for the same log")
    T.truthy(row(f, 1) == before and before:IsShown(), "the same row stays put")
    QW.state.quests[3].objs[1].have = 2
    QW.state.quests[3].objs[1].text = "Okra: 2/3"
    stub.FireEvent("QUEST_LOG_UPDATE")
    stub.RunTimers()
    T.eq(begins, 1, "a real change still refills")
    row(f, 1):Click()
    T.eq(f.quest:IsShown(), true, "the click opens its page")
    local pageBegins = 0
    local qs = f.quest.stack
    local realQ = qs.Begin
    qs.Begin = function(self, ...) pageBegins = pageBegins + 1; return realQ(self, ...) end
    for _ = 1, 5 do stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end
    T.eq(pageBegins, 0, "the page and its Back line stay put too")
    f.quest.stack.pieces[1]:Click()
    T.eq(f.list:IsShown(), true, "Back works")
end)
