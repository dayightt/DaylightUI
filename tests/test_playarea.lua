-- The play area: on a very wide screen the player can keep Daylight UI inside
-- a narrower part of it, centered (General > Size > Play area). Pieces never
-- moved start at its edges, saved spots stay where they are, moves stop at its
-- edges, and shared profiles know the area they were made in.

local stub = require("stub")

local function fakeEncoding()
    local store, n = {}, 0
    local function deep(v)
        if type(v) ~= "table" then return v end
        local o = {}
        for k, x in pairs(v) do o[k] = deep(x) end
        return o
    end
    _G.C_EncodingUtil = {
        SerializeCBOR = function(v) n = n + 1; store[n] = deep(v); return "cbor" .. n end,
        DeserializeCBOR = function(s)
            local i = tonumber(string.match(s, "^cbor(%d+)$"))
            if not i or not store[i] then error("bad cbor") end
            return deep(store[i])
        end,
        CompressString = function(s) return "z" .. s end,
        DecompressString = function(s) return string.sub(s, 2) end,
        EncodeBase64 = function(s) return "b" .. s end,
        DecodeBase64 = function(s) return string.sub(s, 2) end,
    }
end

-- A 32:9 screen (5120x1440) at UI scale 1: 768 units tall, about 2731 wide.
local function login(opts, w, h)
    opts = opts or { module = true, chat = true, infopanel = true }
    opts.before = fakeEncoding
    local DUI = stub.Load(opts)
    stub.SetScreen(w or 5120, h or 1440, 1)
    stub.RunTimers()
    stub.Dismiss()
    return DUI
end

local function inset(DUI)
    return (UIParent:GetWidth() - UIParent:GetHeight() * 16 / 9) / 2
end

local function point(DUI, key)
    local e = DUI.Movers.Get(key)
    return e.frame:GetPoint(1)
end

T.test("play area: Full screen is the default, and every spot is exactly what it was", function()
    local DUI = login()
    local M = DUI.Movers
    T.eq(M.PlayAreaShape(), "full")
    T.near(M.Width(), UIParent:GetWidth(), 1e-9, "the whole width")
    local before = {}
    for _, key in ipairs(M.Keys()) do
        local e = M.Get(key)
        if not e.proxy and e.frame:GetNumPoints() > 0 then before[key] = { e.frame:GetPoint(1) } end
    end
    M.SetPlayArea("16:9")
    stub.Dismiss()
    M.SetPlayArea("full")
    T.isnil(stub.Asked(), "going back to the full screen asks nothing")
    stub.RunTimers()
    for key, p in pairs(before) do
        local now = { M.Get(key).frame:GetPoint(1) }
        for i = 1, 5 do T.eq(now[i], p[i], key .. " is where it was (" .. i .. ")") end
    end
    T.isnil(DaylightUIDB.playArea, "Full screen saves nothing")
end)

T.test("play area: on 32:9 with 16:9, chat, the info panel and the meter start at the area's edges", function()
    local DUI = login()
    local M = DUI.Movers
    DUI:Set("InfoPanel", "meter.detached", true)   -- a meter of its own, in the bottom-right corner
    stub.RunTimers()
    local full = {}
    for _, key in ipairs({ "chat", "infopanel", "infopanel.meter" }) do full[key] = { point(DUI, key) } end
    M.SetPlayArea("16:9")
    stub.Dismiss()
    stub.RunTimers()
    local d = inset(DUI)
    T.truthy(d > 400, "a lot narrower: " .. d)
    T.near(M.Width(), UIParent:GetHeight() * 16 / 9, 1e-6)
    for key, sign in pairs({ chat = 1, infopanel = -1, ["infopanel.meter"] = -1 }) do
        local p, rel, rp, x, y = point(DUI, key)
        T.eq(p, full[key][1], key .. ": held by the same point")
        T.eq(rel, UIParent, key .. ": still on UIParent, no new anchor")
        T.eq(rp, full[key][3])
        T.near(x, full[key][4] + sign * d, 1e-6, key .. ": moved in by the area's inset")
        T.near(y, full[key][5], 1e-6, key .. ": the same height")
    end
    local at, ax = M.DefaultSpot("chat")
    T.eq(at, "BOTTOMLEFT")
    T.near(ax, -M.Width() / 2 + full.chat[4], 1e-6, "its start spot counts from the area's edge")
end)

T.test("play area: the quest tracker's own corner follows the area too", function()
    local world = require("questworld").world({ quests = {} })
    local DUI = stub.Load({ quests = true, before = world })
    stub.SetScreen(5120, 1440, 1)
    stub.RunTimers()
    local M = DUI.Movers
    local tracker = M.Get("quests.tracker") and "quests.tracker"
    T.truthy(tracker, "the tracker's mover")
    local _, rel0, _, x0 = point(DUI, tracker)
    M.SetPlayArea("16:9")
    stub.Dismiss()
    stub.RunTimers()
    local _, rel, _, x = point(DUI, tracker)
    T.eq(rel, rel0)
    T.near(x, x0 - inset(DUI), 1e-6, "in from the right edge by the inset")
end)

T.test("play area: a saved spot stays exactly where it was", function()
    local DUI = login()
    local M = DUI.Movers
    DUI.DB.Positions()["unitframes.focus"] = { 1200, 100 }
    DUI.DB.Positions().chat = { -300, -200 }
    M.ApplyAll()
    stub.RunTimers()
    M.SetPlayArea("16:9")
    stub.Answer(false)
    stub.RunTimers()
    T.deq(DUI.DB.Positions()["unitframes.focus"], { 1200, 100 }, "No: left outside")
    local p, rel, rp, x, y = point(DUI, "unitframes.focus")
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER"); T.eq(x, 1200); T.eq(y, 100)
    T.eq(select(4, point(DUI, "chat")), -300)
end)

local function demo(DUI)
    local f = CreateFrame("Frame", "PlayAreaDemo", UIParent)
    f:SetSize(200, 40)
    DUI.Movers.Register(f, "demo", "Demo", { "CENTER", nil, "CENTER", 0, 0 })
    return f
end

T.test("play area: a drag, a nudge or a typed spot past the area stops at its edge", function()
    local DUI = login()
    local M = DUI.Movers
    DUI.DB.General().magnet = false
    DUI.DB.General().gridSnap = false
    local f = demo(DUI)
    M.SetPlayArea("16:9")
    stub.Dismiss()
    stub.RunTimers()
    local cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local edge = M.Width() / 2 - 100
    local function saved() return DUI.DB.Positions().demo end

    M.Unlock()
    local h = M.Handle("demo")
    f.__center = { cx, cy }
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    f.__center = { cx + 1100, cy + 30 }
    h:GetScript("OnDragStop")(h)
    T.near(saved()[1], edge, 0.6, "a drag past the right edge stops at it")
    T.near(saved()[2], 30, 0.6, "up and down as dropped")

    f.__center = { cx - edge - 3, cy }
    M.Nudge("demo", -1, 0)
    T.near(saved()[1], -edge, 0.6, "a nudge past the left edge stops at it")

    M.SetExact("demo", -2000, 10)
    local _, _, _, x = f:GetPoint(1)
    T.near(x, -edge, 0.6, "a typed spot past it is placed at the edge")
    M.Lock()
end)

T.test("play area: at Full screen a move isn't held in", function()
    local DUI = login()
    local M = DUI.Movers
    DUI.DB.General().magnet = false
    DUI.DB.General().gridSnap = false
    local f = demo(DUI)
    f.__center = { UIParent:GetWidth() / 2 + 1250, UIParent:GetHeight() / 2 }
    M.Save("demo")
    T.near(DUI.DB.Positions().demo[1], 1250, 0.6, "as dropped")
end)

T.test("play area: a change in a fight waits until it's over", function()
    local DUI = login()
    local M = DUI.Movers
    local x0 = select(4, point(DUI, "chat"))
    stub.EnterCombat()
    M.SetPlayArea("16:9")
    T.eq(select(4, point(DUI, "chat")), x0, "not in the fight")
    T.isnil(stub.Asked(), "no question in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.near(select(4, point(DUI, "chat")), x0 + inset(DUI), 1e-6, "once it's over")
end)

T.test("play area: only shapes narrower than the screen are offered", function()
    local DUI = login()
    local M = DUI.Movers
    local _, order = M.PlayAreaChoices()
    T.deq(order, { "full", "21:9", "16:9" }, "32:9: both")
    stub.SetScreen(3440, 1440, 1)
    _, order = M.PlayAreaChoices()
    T.deq(order, { "full", "16:9" }, "a 21:9 screen: only 16:9")
    stub.SetScreen(1920, 1080, 1)
    _, order = M.PlayAreaChoices()
    T.deq(order, { "full" }, "16:9: nothing narrower")
    local row
    for _, g in ipairs(DUI.Options.GetPage("appearance").groups) do
        for _, item in ipairs(g.items) do
            if item.label == "Play area" then row = item end
        end
    end
    T.truthy(row, "the Play area row under Size")
    T.eq(row.hidden(function() end), true, "nothing to pick: the row hides")
    stub.SetScreen(5120, 1440, 1)
    T.falsy(row.hidden(function() end), "a wide screen shows it")
end)

T.test("play area: a shared profile records the area it was made in", function()
    local DUI = login()
    local P, M = DUI.Profiles, DUI.Movers
    M.SetPlayArea("16:9")
    stub.Dismiss()
    stub.RunTimers()
    local p = P.Decode(P.Encode(P.Snapshot()))
    T.near(p.screen[1], M.Width(), 1e-6, "the area's width")
    T.near(p.screen[1] / p.screen[2], 16 / 9, 0.01, "a 16:9 profile")
    T.near(p.full[1], UIParent:GetWidth(), 1e-6, "and the whole screen, for the Edit Mode layout")
end)

T.test("play area: a 16:9 profile imported into a 16:9 area isn't refitted", function()
    local DUI = login(nil, 1920, 1080)
    local P, M = DUI.Profiles, DUI.Movers
    DUI.DB.Positions()["unitframes.focus"] = { 500, 100 }
    DUI.DB.Positions()["unitframes.player"] = { -300, -200 }
    local text = P.Encode(P.Snapshot())
    stub.SetScreen(5120, 1440, 1)
    M.SetPlayArea("16:9")
    stub.Dismiss()
    stub.RunTimers()
    P.ShowImport()
    local box = _G.DaylightUIProfileBox
    box.edit:SetText(text)
    box.name:SetText("Same")
    box.go:GetScript("OnClick")()
    local made = DaylightUIDB.profileData.Same
    T.deq(made.positions["unitframes.focus"], { 500, 100 }, "the same spots")
    T.deq(made.positions["unitframes.player"], { -300, -200 })
    T.isnil(string.find(stub.chat[#stub.chat] or "", "fitted", 1, true), "nothing fitted to say")
end)

T.test("play area: Yes brings a frame outside it in, keeping its gap from its own edge", function()
    local DUI = login()
    local M = DUI.Movers
    local half0 = UIParent:GetWidth() / 2
    DUI.DB.Positions()["unitframes.focus"] = { 1200, 100 }
    DUI.DB.Positions()["unitframes.player"] = { -200, -300 }
    M.ApplyAll()
    stub.RunTimers()
    M.SetPlayArea("16:9")
    stub.RunTimers()
    T.eq(stub.Asked(), "playarea", "asked once")
    stub.Answer(true)
    stub.RunTimers()
    local half = M.Width() / 2
    local pos = DUI.DB.Positions()
    T.near(pos["unitframes.focus"][1], half - (half0 - 1200), 0.6, "as far from the area's right edge as from the screen's")
    T.near(pos["unitframes.focus"][2], 100, 0.6, "the same height")
    T.deq(pos["unitframes.player"], { -200, -300 }, "one inside the area stays")
    T.near(select(4, point(DUI, "unitframes.focus")), pos["unitframes.focus"][1], 0.01, "and the frame is there")
end)

-- The row's own set saves outside DUI:Set, so no SettingChanged redraws the
-- window: the reset arrow has to redraw its row, as the menu does on a pick.
T.test("play area: the reset arrow redraws its row", function()
    local DUI = login()
    DUI.Movers.SetPlayArea("16:9")
    stub.Dismiss()
    stub.RunTimers()
    DUI.OptionsPanel.Show("appearance")
    local row
    for _, card in ipairs(DUI.OptionsPanel.PageFrame().cards) do
        for _, r in ipairs(card.rows) do
            if r.item.label == "Play area" then row = r end
        end
    end
    T.truthy(row, "the Play area row")
    T.eq(row.control.text:GetText(), "16:9")
    T.truthy(row.reset:IsShown(), "off its default: the arrow")
    row.reset:GetScript("OnClick")(row.reset)
    T.eq(DUI.Movers.PlayAreaShape(), "full", "reset")
    T.eq(row.control.text:GetText(), "Full screen", "the box shows it")
    stub.RunOnUpdate(DUI.Motion.Driver(), 1)   -- the arrow fades out
    T.falsy(row.reset:IsShown(), "and the arrow leaves")
end)
