-- The group finder's rail on retail: every page one click away, with what is going on
-- there at its right end. It is drawn again when the game says a page opened, closed or
-- was unlocked, and only while the window is open.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local Retail = DUI.Lfg.Retail
local Data = Retail.Data
local Win = DUI.Win

-- What can add, remove or unlock a page.
local EVENTS = { "PLAYER_LEVEL_CHANGED", "LFG_UPDATE_RANDOM_INFO", "LFG_LIST_AVAILABILITY_UPDATE", "LFG_LOCK_INFO_RECEIVED",
    "TRIAL_STATUS_UPDATE", "UPDATE_EXPANSION_LEVEL", "CLIENT_FEATURE_STATUS_CHANGED" }

local Rail = {}
Retail.Rail = Rail

function Rail.Build(f)
    Retail.rail = Win.Rail(f, { onPick = function(id) Retail.ShowPage(id, true) end })
    local again = Win.Soon(function() return Retail.frame end, Rail.Refresh)
    for _, event in ipairs(EVENTS) do DUI.RegisterEvent(event, again) end
end

function Rail.Set()
    Retail.rail.Set(Data.Rail())
    for _, row in pairs(Retail.rail.rows) do Retail.Press.Rail(row) end
end

-- The rail again. When the page in view is gone or just unlocked, the window follows.
function Rail.Refresh()
    local rail = Retail.rail
    if not rail then return end
    Rail.Set()
    if Retail.page and not rail.rows[Retail.page] then return Retail.ShowPage(Data.Default()) end
    if Retail.shownLock ~= Data.Locked(Retail.page) then Retail.ShowPage(Retail.page) end
end

-- One page's right end, from that page's own events.
function Retail.Badge(id)
    if Retail.rail and Retail.frame:IsVisible() then Retail.rail.Value(id, Data.Locked(id) == nil and Data.Badge(id) or nil) end
end
