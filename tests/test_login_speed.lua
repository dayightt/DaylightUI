local stub = require("stub")

-- The login used to lay the whole UI out, then do it all again on the next
-- frame: the first scale put on while loading always counted as a change.

local function login(opts)
    opts = opts or {}
    local seen = { style = 0 }
    local DUI, ns = stub.Load({ game = opts.game, module = true, login = false, before = function()
        stub.SetScreen(2560, 1440, 1)
        _G.DaylightUIDB = opts.sv or { uiScale = 0.7, uiScaleGame = 1 }
        if opts.combat then stub.combat = true end
    end })
    DUI.On("StyleChanged", function() seen.style = seen.style + 1 end)
    if opts.early then opts.early(DUI) end
    stub.FireEvent("PLAYER_LOGIN")
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
    return DUI, ns, seen
end

for _, game in ipairs({ "forever", "retail" }) do
    local G = game == "retail" and "retail" or nil

    T.test("login speed: " .. game .. ", a saved UI scale is laid out once", function()
        local DUI, _, seen = login({ game = G })
        T.near(UIParent:GetScale(), 0.7)
        T.eq(seen.style, 0, "no second repaint")
        -- The client's late events change nothing either.
        stub.FireEvent("UI_SCALE_CHANGED")
        stub.FireEvent("DISPLAY_SIZE_CHANGED")
        stub.RunTimers()
        T.eq(seen.style, 0)
        -- A real change still repaints.
        DUI.Pixel.SetUIScale(0.9)
        stub.RunTimers()
        T.eq(seen.style, 1)
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("login speed: the frames come out the same size as after a repaint", function()
    local DUI, ns = login({ early = function()
        stub.SetScreen(2560, 1440, 1)   -- the client puts its own scale on while loading
        stub.FireEvent("UI_SCALE_CHANGED")
    end })
    local f = ns.frames.player
    local shell = DUI.Style.GetShell(f)
    local w, h, sw, unit = f:GetWidth(), f:GetHeight(), shell:GetWidth(), DUI.Pixel.Unit(f)
    DUI.RepaintStyle()
    stub.RunTimers()
    T.near(f:GetWidth(), w); T.near(f:GetHeight(), h); T.near(shell:GetWidth(), sw)
    T.near(DUI.Pixel.Unit(f), unit)
end)

T.test("login speed: the areas still hear that the scale moved", function()
    local told = 0
    login({ early = function(DUI)
        UIParent:SetScale(1)
        DUI.RegisterEvent("UI_SCALE_CHANGED", function() told = told + 1 end)
    end })
    T.eq(told, 1)
end)

T.test("login speed: a reload in a fight repaints when the fight ends", function()
    local _, _, seen = login({ combat = true })
    stub.LeaveCombat()
    stub.RunTimers()
    T.near(UIParent:GetScale(), 0.7)
    T.truthy(seen.style >= 1, "the scale could only change now")
end)
