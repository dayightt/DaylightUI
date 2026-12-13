-- A panel hung on a window's right edge, in the window's own look: extra detail kept
-- beside a page instead of over it (the inspect window's stats). It is the window's
-- child, so it opens, fades, closes and is dragged with it, and Room makes space for
-- it while it shows.
--
--   local side = Win.Side(f, {
--       w = 230,                       -- its width; its height is the window's
--       build = function(panel) end,   -- once, made the first time it shows
--       fill = function(panel) end,    -- each time it shows, and from side.Fill()
--   })
--   side.Show(on, animate)   -- slide out or away (animate), or snap
--   side.Shown()             -- what it was last told
--   side.Fill()              -- refill while it shows

local _, DUI = ...
local Win = DUI.Win

Win.SIDE_GAP = 6      -- between the window's edge and the panel
Win.SIDE_SLIDE = 24   -- how far under the window it slides from

function Win.Side(f, spec)
    local side = { w = spec.w, f = f }
    local p = CreateFrame("Frame", nil, f)
    side.panel = p
    p:SetSize(spec.w, spec.h or f:GetHeight())
    p:EnableMouse(true)
    DUI.Style.Shell(p, { window = f.spec and f.spec.back or true })
    p:Hide()
    f.sideW = 0
    local shown, built = false, false

    local function place(dx)
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", f, "TOPRIGHT", Win.SIDE_GAP + (dx or 0), 0)
    end
    place()

    function side.Shown() return shown end

    function side.Fill()
        if shown and built and spec.fill then spec.fill(p) end
    end

    function side.Show(on, animate)
        on = on and true or false
        local was = shown
        shown = on
        f.sideW = on and (spec.w + Win.SIDE_GAP) or 0
        local Feel = Win.Feel
        local function at(t)
            place(-Win.SIDE_SLIDE * (1 - t))
            p:SetAlpha(t)
        end
        if on then
            if not built then
                built = true
                if spec.build then spec.build(p) end
            end
            p:Show()
            side.Fill()
            if animate and not was then
                Feel.Run(p, "side", 0, 1, DUI.Motion.NORMAL, "cubic", at)
            else
                Feel.Cancel(p, "side")
                at(1)
            end
        elseif animate and was and p:IsShown() then
            Feel.Run(p, "side", 1, 0, DUI.Motion.NORMAL, "cubic", at, function() p:Hide() end)
        else
            Feel.Cancel(p, "side")
            p:Hide()
            at(1)
        end
        if was ~= on and Win.Room and Win.IsOpen(f) then Win.Room.Changed(f) end
    end

    return side
end
