-- Retail's filter button for the Friends and Recent allies pages: a menu of switches
-- beside the search box, several on at once. In one group any of the picked ones will
-- do, and every group with a pick has to agree.

local _, DUI = ...
DUI.Social = DUI.Social or {}
local ns = DUI.Social
local L = DUI.L

local Filter = {}
ns.Filter = Filter

local function W() return DUI.Widgets end

Filter.STATUS = { "on", "away", "busy", "off" }
function Filter.StatusWord(s)
    return s == "on" and (SOCIAL_UI_PRESENCE_TYPE_LABEL_ONLINE or L["Online"]) or s == "away" and (SOCIAL_UI_PRESENCE_TYPE_LABEL_AWAY or L["Away"])
        or s == "busy" and (SOCIAL_UI_PRESENCE_TYPE_LABEL_BUSY or L["Busy"]) or SOCIAL_UI_PRESENCE_TYPE_LABEL_OFFLINE or L["Offline"]
end

-- The status group, the same on both pages. test(row, value) says whether a row fits.
function Filter.Status()
    local g = { id = "status", title = SOCIAL_FILTER_DROPDOWN_STATUS or L["Status"], test = function(x, v) return x.status == v end }
    for i, s in ipairs(Filter.STATUS) do g[i] = { value = s, text = Filter.StatusWord(s) } end
    return g
end

-- groups(): { { id, title, test, { value, text }, ... }, ... }, read as the menu opens.
function Filter.New(page, groups, changed)
    local f = { on = {} }
    local function any()
        for _, picks in pairs(f.on) do if next(picks) ~= nil then return true end end
        return false
    end
    f.Any = any
    f.button = W().IconButton(page, "ui-filter.png", function()
        return FILTER or L["Filter"], any() and L["Right-click: show everyone"] or nil
    end, function(self, mouse)
        if mouse == "RightButton" then
            f.on = {}
            self.SetLit(false)
            return changed()
        end
        local keys, values, titles, of = {}, {}, {}, {}
        for _, g in ipairs(groups()) do
            keys[#keys + 1] = g.id
            values[g.id], titles[g.id] = g.title, true
            for i, o in ipairs(g) do
                local k = g.id .. ":" .. i
                keys[#keys + 1] = k
                values[k], of[k] = o.text, { g.id, o.value }
            end
        end
        W().OpenMenu(self, keys, values, nil, function(k)
            local o = of[k]
            if not o then return end
            local picks = f.on[o[1]] or {}
            f.on[o[1]] = picks
            picks[o[2]] = not picks[o[2]] or nil
            f.button.SetLit(any())
            changed()
        end, 180, { titles = titles, keepOpen = true, rows = 16,
            checked = function(k) local o = of[k]; return o ~= nil and f.on[o[1]] ~= nil and f.on[o[1]][o[2]] == true end })
    end, W().INPUT_H)
    f.button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    function f.Keep(x)
        if not any() then return true end
        for _, g in ipairs(groups()) do
            local picks = f.on[g.id]
            if picks and next(picks) ~= nil then
                local fits = false
                for v in pairs(picks) do fits = fits or g.test(x, v) == true end
                if not fits then return false end
            end
        end
        return true
    end
    return f
end
