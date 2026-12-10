-- Tracked currencies in the footer next to the money, from the game's own
-- backpack list (C_CurrencyInfo.GetBackpackCurrencyInfo). Can be turned off.
-- Each one takes the clicks the game's backpack currencies take: a click opens
-- the Currency page, Shift-click links it while typing, else stops tracking it.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style = DUI.Style

local Currency = {}
ns.Currency = Currency

Currency.SIZE = 14
Currency.GAP = 8
Currency.MAX = 6             -- the footer only has so much room

-- The Currency page, as the game's tracked currencies open it, out of a fight.
-- With the mouse, a shut character window is opened first by a secure click on
-- the game's own button (Currency.Over), as if the player pressed it; this then
-- turns it to the page. Opening it from Daylight UI's code instead would run
-- the game's panel code under Daylight UI's taint, and the next window the game
-- opened (the world map) would have its protected calls blocked.
function Currency.OpenPage()
    if InCombatLockdown() then return end
    local follow = DUI.Char and DUI.Char.Follow
    if follow and follow.TogglePage then DUI.SafeCall(follow.TogglePage, "TokenFrame") end
end

Currency.OPEN_CLICK = "/click CharacterMicroButton"

-- The secure button over a hovered currency. Its plain click opens the game's
-- character window when it's shut; every click then goes on to Currency.Click.
local caster
function Currency.Over(b)
    if InCombatLockdown() or not (DUI.Win and DUI.Win.Caster) or (DUI.Pad and DUI.Pad.On()) then return end
    if type(_G.CharacterMicroButton) ~= "table" or type(_G.CharacterFrame) ~= "table" then return end
    if not caster then
        caster = DUI.Win.Caster({ name = "DaylightUIBagCurrency",
            above = function() return caster and caster.over and caster.over:GetParent() end,
            enter = function(s) local fn = s:GetScript("OnEnter"); if fn then fn(s) end end,
            leave = function(s) local fn = s:GetScript("OnLeave"); if fn then fn(s) end end,
            -- Asked again at the click: C may have opened it since the hover.
            pre = function(_, button)
                local b = caster.button
                if b and button == "LeftButton" then
                    b:SetAttribute("type1", (not CharacterFrame:IsShown()) and "macro" or nil)
                end
            end,
            post = function(s, button) if button == "LeftButton" then Currency.Click(s.currencyID) end end })
    end
    local c = caster
    if c.button and c.button.row == b and c.button:IsShown() then return end
    c.over = b
    c.Over(b, { type1 = (not CharacterFrame:IsShown()) and "macro" or nil, macrotext1 = Currency.OPEN_CLICK })
end

function Currency.Click(id)
    if type(id) ~= "number" then return end
    local C = C_CurrencyInfo
    if IsModifiedClick("CHATLINK") then
        local link = type(C.GetCurrencyLink) == "function" and C.GetCurrencyLink(id) or nil
        if link and DUI.InsertLink(link) then return end
    end
    if IsModifiedClick("TOKENWATCHTOGGLE") then
        if type(C.SetCurrencyBackpackByID) == "function" then C.SetCurrencyBackpackByID(id, false) end
        DUI.Fire("BackpackCurrencyChanged")
        return
    end
    Currency.OpenPage()
end

local function slot(f, i)
    f.currencySlots = f.currencySlots or {}
    local b = f.currencySlots[i]
    if b then return b end
    b = CreateFrame("Button", nil, f)
    b:SetSize(Currency.SIZE, Currency.SIZE)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    Style.CropIcon(b.icon)
    b.count = Style.Text(b, Style.SIZE.tiny, "LEFT")
    Style.InkText(b.count, "VALUE")
    b:SetScript("OnClick", function(self) Currency.Click(self.currencyID) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:Hide()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if not (self.index and pcall(GameTooltip.SetBackpackToken, GameTooltip, self.index)) then
            GameTooltip:SetText(CURRENCY or L["Currency"], 1, 1, 1)
        end
        local Tips = DUI.Tips
        Tips.Clear()
        Tips.Hint(L["Shift-click: stop showing it in your bag"])
        Tips.Flush(GameTooltip)
        GameTooltip:Show()
        DUI.SafeCall(Currency.Over, self)
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.currencySlots[i] = b
    return b
end

-- Lays out tracked currencies right to left from the money. Hides them (and
-- puts the money back) when the option is off or nothing is tracked.
function Currency.Update(f)
    if not f or f.kind ~= "bag" then return end
    local show = ns.Setting("showCurrency") ~= false
    local fn = C_CurrencyInfo and C_CurrencyInfo.GetBackpackCurrencyInfo
    local n, right = 0, f.money
    if show and type(fn) == "function" then
        for i = 1, Currency.MAX do
            local ok, info = pcall(fn, i)
            if not ok or type(info) ~= "table" then break end
            n = n + 1
            local b = slot(f, n)
            b.icon:SetTexture(DUI.Art(info.iconFileID))
            local text = tostring(info.quantity or 0)
            if #text > 5 and type(AbbreviateNumbers) == "function" then
                local aok, s = pcall(AbbreviateNumbers, info.quantity)
                if aok and s then text = s end
            end
            b.count:SetText(text)
            b.index, b.currencyID = i, info.currencyTypesID
            -- The count sits to the right of its icon, so the count is what anchors to
            -- the next thing over (the money or the previous currency).
            b.count:ClearAllPoints()
            b.count:SetPoint("RIGHT", right, "LEFT", n == 1 and -10 or -Currency.GAP, 0)
            b:ClearAllPoints()
            b:SetPoint("RIGHT", b.count, "LEFT", -2, 0)
            b:Show()
            right = b
        end
    end
    for i = n + 1, #(f.currencySlots or {}) do f.currencySlots[i]:Hide() end
end

-- Tracked or untracked from the Currency page or a Shift-click here: no game
-- event comes for it.
DUI.On("BackpackCurrencyChanged", function()
    if ns.window then Currency.Update(ns.window) end
end)
