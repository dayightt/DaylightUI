-- Undo in the options window: one step per thing the player did, taken back
-- exactly, newest first, and nothing listed that can't be put back whole.
local stub = require("stub")
local RW = require("retailworld")

-- Kept outside the profile, like one of the game's own settings.
local game = {}

local function demoPages()
    return {
        { id = "main", label = "Undo test", groups = {
            { label = "Card one", items = {
                { type = "toggle", key = "on", label = "Switch" },
                { type = "toggle", key = "hidden", label = "Hide it", invert = true },
                { type = "slider", key = "size", label = "Size", min = 0, max = 100, step = 1 },
                { type = "dropdown", key = "look", label = "Look", values = { a = "A", b = "B" },
                  onPick = function(k)
                      if k == "b" then
                          DaylightUI:Set("UndoTest", "size", 77)
                          DaylightUI:Set("UndoTest", "tint", { 0, 0, 0 })
                      end
                  end },
                { type = "color", key = "tint", label = "Tint" },
                { type = "toggle", key = "slow", label = "Needs reload", reload = true },
                -- Swaps numbers in beside its own setting, as a frame style does.
                { type = "dropdown", label = "Style", values = { x = "X", y = "Y" },
                  get = function() return DaylightUI:Get("UndoTest", "style") end,
                  set = function(v)
                      local db = DaylightUI:GetModule("UndoTest").db
                      db.style = v
                      db.box.w, db.box.kept = db.box.w + 100, { old = db.box.w }
                      DaylightUI:Set("UndoTest", "style", v)
                  end,
                  default = function() return "x" end },
                { type = "toggle", label = "Game switch",
                  get = function() return game.on end,
                  set = function(v) DaylightUI.AfterCombat(function() game.on = v end, "undotest") end,
                  default = function() return false end },
                { type = "dropdown", label = "Settings for", values = { p = "Player", t = "Target" },
                  get = function() return game.pick end, set = function(v) game.pick = v end },
                { type = "dropdown", label = "Area", undo = false, values = { p = "P", t = "T" },
                  get = function() return game.area end, set = function(v) game.area = v end,
                  default = function() return "p" end },
                { type = "button", label = "Fill in", func = function() DaylightUI:Set("UndoTest", "extra.deep.key", 5) end },
                { type = "button", label = "Moves frames", func = function()
                    DaylightUI.DB.Positions().undotest = { 1, 2 }
                    DaylightUI:Set("UndoTest", "size", 1)
                end },
            } },
        } },
        { id = "other", label = "Other test", groups = {
            { label = "First", tab = "Basics", items = { { type = "toggle", key = "o1", label = "Other one" } } },
            { label = "Second", tab = "More", items = {
                { type = "toggle", key = "o2", label = "Other two" },
                { type = "toggle", label = "Other game",
                  get = function() return game.other end, set = function(v) game.other = v end,
                  default = function() return false end },
            } },
        } },
    }
end

local function load(opts)
    game = { on = false, pick = "p", area = "p", other = false }
    local spec = { login = false, module = true }
    for k, v in pairs(opts or {}) do spec[k] = v end
    if spec.game == "retail" then
        spec.before = function() RW.Player({ class = "MAGE", spec = 1 }) end
    end
    local DUI = stub.Load(spec)
    DaylightUI:RegisterModule("UndoTest", { label = "Undo test", options = { pages = demoPages() },
        defaults = { on = true, hidden = false, size = 10, look = "a", tint = { 1, 0, 0 }, slow = false, style = "x",
                     box = { w = 50 }, list = { order = { 1 }, things = {} }, o1 = true, o2 = true } })
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    -- A character new to it has the setup guide up, whose preview isn't listed.
    DUI.InstallerUI.IsShown = function() return false end
    DUI.InstallerDraft.Active = function() return false end
    stub.Dismiss()
    stub.errors = {}
    DUI.OptionsPanel.Show("UndoTest.main")
    return DUI, DUI.OptionsPanel, DUI.Options.Undo
end

local function rowNamed(P, label)
    for _, card in ipairs(P.PageFrame().cards) do
        for _, row in ipairs(card.rows) do if row.item.label == label then return row end end
    end
    error("no row " .. label)
end

-- Every action happens at a moment of its own, with a frame in between.
local function tick(DUI)
    stub.RunOnUpdate(DUI.Options.Undo.watch, 0.01)
    stub.RunTimers()
    stub.Advance(1)
end
local function set(DUI, P, label, value)
    tick(DUI)
    local row = rowNamed(P, label)
    DUI.Options.Set(row.page, row.item, value)
    tick(DUI)
end
local function press(DUI, P, label)
    tick(DUI)
    rowNamed(P, label).item.func()
    tick(DUI)
end
local function settle(DUI)
    stub.RunTimers()
    for _ = 1, 40 do
        for _, d in ipairs({ DUI.Motion.Driver() or false, DUI.Win.Feel.Driver() or false }) do
            if d then stub.RunOnUpdate(d, 0.05) end
        end
    end
    stub.RunTimers()
end
local function undo(P) return P.UndoButton():Click() end
local function get(key) return DaylightUI:Get("UndoTest", key) end
local function name(U) return U.Peek() and U.Label(U.Peek()) end

for _, client in ipairs({ "forever", "retail" }) do
    T.test("undo (" .. client .. "): the button comes with the first change and steps back, newest first", function()
        local DUI, P, U = load({ game = client })
        T.eq(#P.HeaderControls(), 1, "nothing to undo: Reset page alone, as before")
        local controls = P.Header().controls
        T.falsy(P.UndoButton():IsShown())
        set(DUI, P, "Switch", false)
        set(DUI, P, "Size", 40)
        settle(DUI)
        T.truthy(P.UndoButton():IsShown())
        T.eq(P.HeaderControls()[1], P.UndoButton(), "left of the rest")
        local point, rel, relPoint, x = P.ResetButton():GetPoint(1)
        T.eq(point .. relPoint, "RIGHTRIGHT")
        T.eq(x, 0, "Reset page hasn't moved")
        T.eq(rel, controls)
        T.eq(name(U), "Size")
        undo(P)
        T.eq(get("size"), 10)
        T.eq(get("on"), false, "only the newest")
        T.eq(name(U), "Switch")
        undo(P)
        T.eq(get("on"), true)
        T.eq(U.Count(), 0)
        settle(DUI)
        T.falsy(P.UndoButton():IsShown(), "gone again")
        T.eq(#P.HeaderControls(), 1)
        T.eq(#stub.errors, 0, stub.errors[1])
    end)
end

T.test("undo: the module hears the old value once, as from the player's own change", function()
    local DUI, P = load()
    set(DUI, P, "Look", "b")
    local heard = {}
    DUI:GetModule("UndoTest").OnSettingChanged = function(_, path, v) heard[#heard + 1] = path .. "=" .. tostring(v) end
    undo(P)
    T.eq(table.concat(heard, " "), "look=a")
end)

T.test("undo: a slider drag is one step back to where it began, previewed or not", function()
    local DUI, P, U = load()
    local function drag(row, ...)
        tick(DUI)
        local s = row.control.slider
        s:GetScript("OnMouseDown")(s, "LeftButton")
        for _, v in ipairs({ ... }) do
            s:GetScript("OnValueChanged")(s, v, true)
            stub.RunOnUpdate(U.watch, 0.01)
            stub.Advance(0.7)   -- a slow hand: longer than nudges are held together
        end
        s:GetScript("OnMouseUp")(s, "LeftButton")
        tick(DUI)
    end
    drag(rowNamed(P, "Size"), 20, 30, 40)
    T.eq(get("size"), 40)
    T.eq(U.Count(), 1, "one drag, one step")
    drag(rowNamed(P, "Size"), 45, 60)
    T.eq(U.Count(), 2, "the next drag is its own")
    drag(rowNamed(P, "Size"), 70, 60)
    T.eq(U.Count(), 2, "dragged away and back: nothing to undo")
    undo(P)
    T.eq(get("size"), 40)
    undo(P)
    T.eq(get("size"), 10)

    -- The player frame's page writes the steps of a drag straight into the
    -- settings for its preview.
    P.Show("UnitFrames.player")
    local card, row = P.PageFrame().Find("player.width")
    P.SetTab(card.tab)
    local before = DUI:Get("UnitFrames", "player.width")
    drag(row, before + 10, before + 20, before + 30)
    T.eq(DUI:Get("UnitFrames", "player.width"), before + 30)
    T.eq(U.Count(), 1)
    undo(P)
    T.eq(DUI:Get("UnitFrames", "player.width"), before, "the width before the drag, not its last preview")
end)

T.test("undo: every color tried in the picker is one step, and Cancel leaves none", function()
    local DUI, P, U = load()
    local cp = stub.ColorPicker()
    local function red() return table.concat(get("tint"), " ") end
    local was = red()
    rowNamed(P, "Tint").control:Click()
    for i = 1, 3 do
        stub.Advance(2)
        cp:Move(0, i / 4, 1)
        stub.RunOnUpdate(U.watch, 0.01)
    end
    cp:Okay()
    tick(DUI)
    T.eq(U.Count(), 1)
    undo(P)
    T.eq(red(), was)
    tick(DUI)
    rowNamed(P, "Tint").control:Click()
    cp:Move(0, 1, 1)
    stub.Advance(1)
    cp:Cancel()
    tick(DUI)
    T.eq(red(), was)
    T.eq(U.Count(), 0, "canceled: nothing to undo")
end)

T.test("undo: a choice that sets others comes back whole, in one step", function()
    local DUI, P, U = load()
    set(DUI, P, "Size", 33)
    tick(DUI)
    local row = rowNamed(P, "Look")
    row.control:Click()   -- through the menu: its onPick runs after the save
    for i = 1, 5 do
        local r = DUI.Widgets.MenuRow(i)
        if r and r.key == "b" then r:Click() break end
    end
    tick(DUI)
    T.eq(get("size"), 77, "the menu's choice went through")
    T.eq(U.Count(), 2)
    T.eq(name(U), "Look")
    undo(P)
    T.eq(get("look") .. get("size") .. get("tint")[1], "a331")
end)

T.test("undo: what a row wrote beside its own setting without a word comes back too", function()
    local DUI, P, U = load()
    set(DUI, P, "Style", "y")
    T.eq(get("box.w"), 150)
    undo(P)
    T.eq(get("style"), "x")
    T.eq(get("box.w"), 50)
    T.isnil(get("box.kept"), "wasn't there before")
    T.eq(U.Count(), 0)
end)

T.test("undo: a setting that was never there is taken away again, not set to something", function()
    local DUI, P, U = load()
    press(DUI, P, "Fill in")
    T.eq(get("extra.deep.key"), 5)
    T.eq(name(U), "Fill in")
    undo(P)
    T.isnil(DUI:GetModule("UndoTest").db.extra, "no empty tables left behind")
end)

T.test("undo: Reset page is one step and puts every row back exactly", function()
    local DUI, P, U = load()
    set(DUI, P, "Switch", false)
    set(DUI, P, "Size", 40)
    set(DUI, P, "Tint", { 0.2, 0.3, 0.4 })
    set(DUI, P, "Style", "y")
    set(DUI, P, "Game switch", true)
    local n = U.Count()
    local reset = P.ResetButton()
    reset:Click()
    stub.Advance(1)
    reset:Click()
    tick(DUI)
    T.eq(get("size"), 10)
    T.eq(game.on, false)
    T.eq(U.Count(), n + 1, "one step for the whole page")
    T.eq(name(U), "Reset page")
    undo(P)
    T.eq(get("on"), false)
    T.eq(get("size"), 40)
    T.eq(table.concat(get("tint"), " "), "0.2 0.3 0.4")
    T.eq(get("style") .. get("box.w"), "y150", "with the numbers the style had")
    T.eq(game.on, true, "the game's own setting too")
    -- A row's own reset arrow.
    tick(DUI)
    DUI.Options.ResetItem(DUI.Options.GetPage("UndoTest.main"), rowNamed(P, "Size").item)
    tick(DUI)
    T.eq(get("size"), 10)
    undo(P)
    T.eq(get("size"), 40)
end)

T.test("undo: a game setting changed in a fight waits for its end, and so does its undo", function()
    local DUI, P, U = load()
    stub.combat = true
    set(DUI, P, "Game switch", true)
    set(DUI, P, "Size", 40)
    T.eq(game.on, false, "held")
    T.eq(U.Count(), 2)
    undo(P)
    T.eq(get("size"), 10, "saved at once, in the fight too")
    undo(P)
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    stub.RunTimers()
    T.eq(game.on, false, "the last word was the undo's")
    T.eq(#stub.errors, 0, stub.errors[1])
end)

T.test("undo: what can't be put back whole isn't listed", function()
    local DUI, P, U = load()
    set(DUI, P, "Settings for", "t")
    set(DUI, P, "Area", "t")
    T.eq(U.Count(), 0, "a row picking what the page shows, and one that does more than it tells")
    press(DUI, P, "Moves frames")
    T.eq(get("size"), 1)
    T.eq(U.Count(), 0, "it moved a frame too")
    -- A list of the page's own, writing one half without a word.
    tick(DUI)
    get("list.things").new = { 1 }
    DUI:Set("UndoTest", "list.order", { 1, "new" })
    tick(DUI)
    T.eq(U.Count(), 0)
    -- Saying only what it did, it is listed.
    DUI:Set("UndoTest", "list.order", { "new", 1 })
    tick(DUI)
    T.eq(U.Count(), 1)
    undo(P)
    T.eq(table.concat(get("list.order"), " "), "1 new")
end)

T.test("undo: a change made elsewhere since is never written over", function()
    local DUI, P, U = load()
    set(DUI, P, "Switch", false)
    set(DUI, P, "Size", 40)
    P.Toggle()
    settle(DUI)
    T.falsy(P.Frame():IsShown(), "closed")
    DUI:Set("UndoTest", "size", 90)
    P.Show("UndoTest.main")
    settle(DUI)
    T.eq(name(U), "Switch", "the size step is gone, the one under it stays through closing")
    undo(P)
    T.eq(get("size"), 90)
    T.eq(get("on"), true)
    -- The same for a row whose value lives in the game.
    set(DUI, P, "Game switch", true)
    game.on = false
    T.isnil(U.Peek())
end)

T.test("undo: the setup guide's preview and changes with the window closed aren't listed", function()
    local DUI, P, U = load()
    DUI.InstallerDraft.Active = function() return true end
    set(DUI, P, "Size", 40)
    DUI:Set("UndoTest", "look", "b")
    T.eq(U.Count(), 0)
    DUI.InstallerDraft.Active = function() return false end
    P.Toggle()
    settle(DUI)
    DUI:Set("UndoTest", "size", 50)
    P.Show("UndoTest.main")
    T.eq(U.Count(), 0)
end)

T.test("undo: the last 20 changes, no more", function()
    local DUI, P, U = load()
    for i = 1, 25 do set(DUI, P, "Size", 10 + i) end
    T.eq(U.Count(), 20)
    for _ = 1, 25 do undo(P); tick(DUI) end
    T.eq(get("size"), 15, "the first five are past it")
    T.eq(U.Count(), 0)
end)

T.test("undo: another profile's settings in place clear the list", function()
    local DUI, P, U = load()
    set(DUI, P, "Size", 40)
    -- What an import into this profile does: new tables in the same profile.
    local p = DUI.DB.Active()
    p.general, p.modules = DUI.DB.Copy(p.general), DUI.DB.Copy(p.modules)
    DUI.DB.Repoint()
    T.isnil(U.Peek())
    T.falsy(P.Undo())
    T.eq(get("size"), 40, "untouched")
    set(DUI, P, "Size", 41)
    undo(P)
    T.eq(get("size"), 40, "and it goes on from there")
end)

T.test("undo: a setting that needs a reload asks only while it differs from the session's start", function()
    local DUI, P = load()
    set(DUI, P, "Needs reload", true)
    T.eq(stub.Asked(), "reload")
    stub.Dismiss()
    undo(P)
    T.eq(get("slow"), false)
    T.isnil(stub.Asked(), "back as it started: nothing to reload for")
    set(DUI, P, "Needs reload", true)
    stub.Dismiss()
    set(DUI, P, "Needs reload", false)
    stub.Dismiss()
    undo(P)
    T.eq(get("slow"), true)
    T.eq(stub.Asked(), "reload", "different again: asks")
    stub.Dismiss()
end)

T.test("undo: a change on another page opens it at the row, tab and all", function()
    local DUI, P, U = load()
    P.Show("UndoTest.other")
    P.SetTab("More")
    set(DUI, P, "Other two", false)
    set(DUI, P, "Other game", true)
    P.Show("UndoTest.main")
    undo(P)
    T.eq(game.other, false)
    T.eq(P.Current(), "UndoTest.other", "a row with no name of its own")
    T.eq(P.PageFrame().tab, "More")
    local row = rowNamed(P, "Other game")
    T.truthy(row.flash and row.flash:IsShown(), "lit")
    P.Show("UndoTest.main")
    undo(P)
    T.eq(P.Current(), "UndoTest.other")
    T.eq(P.PageFrame().tab, "More")
    row = rowNamed(P, "Other two")
    T.truthy(row.flash and row.flash:IsShown())
    T.eq(get("o2"), true)
    T.eq(U.Count(), 0)
end)

T.test("undo: the tooltip names the step and where it is", function()
    local DUI, P = load()
    set(DUI, P, "Size", 40)
    settle(DUI)
    local title, text
    local was = DUI.Widgets.Tooltip
    DUI.Widgets.Tooltip = function(_, a, b) title, text = a, b end
    stub.MouseEnter(P.UndoButton())
    T.eq(title, "Undo: Size")
    T.truthy(text:find("Undo test", 1, true) and text:find("Card one", 1, true), text)
    DUI.Widgets.Tooltip = was
end)

T.test("undo: Ctrl + Z works while the player has nothing on it, and is never taken otherwise", function()
    local DUI, P, U = load()
    local keys = P.Frame().keys
    local function ctrlZ()
        stub.ctrl = true
        keys:GetScript("OnKeyDown")(keys, "Z")
        stub.ctrl = false
        local taken = not keys:GetPropagateKeyboardInput()
        keys:GetScript("OnKeyUp")(keys, "Z")
        return taken
    end
    T.falsy(ctrlZ(), "nothing to undo: the game gets the key")
    set(DUI, P, "Size", 40)
    stub.bindings.JUMP = { "CTRL-Z" }
    T.falsy(ctrlZ(), "bound: the game gets it")
    T.eq(get("size"), 40)
    stub.bindings.JUMP = nil
    keys:GetScript("OnKeyDown")(keys, "Z")
    T.truthy(keys:GetPropagateKeyboardInput(), "Z alone is the game's")
    T.eq(U.Count(), 1)
    T.truthy(ctrlZ())
    T.eq(get("size"), 10)
end)
