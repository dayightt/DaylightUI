-- The Home page at the options window's narrowest: the support buttons stay
-- on Home's own slab, clear of everything, and the profiles slab's words wrap
-- inside it.
local stub = require("stub")

local function home()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("home")
    return DUI, DUI.OptionsPanel
end

local function settle()
    for _ = 1, 40 do
        stub.RunTimers()
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end
    end
end

-- 7 px per letter, wrapped to the text's width, 14 px per line.
local function measure(fs)
    local text = (fs.__text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local w = #text * 7
    local box = fs:GetWidth()
    local lines = (box and box > 0) and math.max(1, math.ceil(w / box)) or 1
    return math.min(w, box and box > 0 and box or w), lines * 14
end

T.test("home: the support buttons sit on Home's third slab at any width, never in the header", function()
    local DUI, P = home()
    T.eq(P.MIN[1], 860, "the window's least width stays")
    T.eq(P.HeaderExtra(), 0, "no row of support buttons in the header")
    local h = DUI.OptionsHome.Current()
    for _, size in ipairs({ { 1000, 680 }, { 860, 560 }, { 1600, 900 } }) do
        P.Resize(size[1], size[2])
        settle()
        local slab = h.slabs[3]
        for _, b in ipairs({ h.vip, h.tip, h.donors }) do
            T.truthy(b:IsVisible(), size[1] .. ": shown")
            T.eq(b:GetParent(), slab, "on the support slab")
            local _, _, _, x = b:GetPoint(1)
            T.truthy(x >= 0, "inside its left edge")
        end
        T.truthy(26 + h.tip:GetWidth() <= slab:GetWidth(), size[1] .. ": Tip Daylight fits its slab")
    end
end)

T.test("home: the shared profiles slab's words wrap inside it on a narrow window", function()
    local DUI, P = home()
    stub.measure = measure
    local h = DUI.OptionsHome.Current()
    P.Resize(860, 560)
    settle()
    local slab = h.slabs[2]
    T.truthy(slab.text:GetWidth() <= slab:GetWidth() - 48, "held to the slab")
    T.truthy(slab.text:GetWidth() > 0)
    stub.measure = nil
end)

T.test("rail: its scroll thumb rides inside the rail's edge, clear of the page", function()
    local _, P = home()
    local nav = P.Nav()
    local bar = nav.railScroll.bar
    T.eq(bar:GetParent(), nav.rail, "drawn on the rail")
    local p, to, rel, x = bar:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(to, nav.railScroll); T.eq(rel, "TOPRIGHT")
    local right = nav.railScroll:GetWidth() + x + bar:GetWidth()
    T.truthy(right < nav.rail:GetWidth(), "inside the rail's edge")
    T.truthy(x < 0, "over the rail's rows, not the page")
end)
