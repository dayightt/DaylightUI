local stub = require("stub")

-- Text that tells a player where a setting lives names the place as the
-- options window lists it: "Group › Page", then " · Card" for a card on it.
-- The old window's "General > Appearance" style points at places that are
-- gone, so no shipped string may use it.

local ALL = { "module", "actionbars", "buffs", "skins", "bags", "nameplates", "tooltip", "procs", "qol",
              "auctionhouse", "chat", "infopanel", "quests" }

local function loadAll()
    local spec = { login = false }
    for _, name in ipairs(ALL) do spec[name] = true end
    local DUI = stub.Load(spec)
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    return DUI
end

local function shippedFiles()
    local tocs = { "DaylightUI.toc" }
    for line in io.lines(".pkgmeta") do
        local folder = line:gsub("\r", ""):match("^%s*DaylightUI/(DaylightUI_[%w_]+):")
        if folder then tocs[#tocs + 1] = folder .. "/" .. folder .. ".toc" end
    end
    local files, seen = {}, {}
    for _, toc in ipairs(tocs) do
        for _, f in ipairs(assert(stub.TocFiles(toc:match("([^/]+)%.toc$")), toc)) do
            local p = f.path
            if p:find("%.lua$") and not seen[p] and not p:find("Locales/", 1, true) and not p:find("Libs/", 1, true) then
                seen[p] = true
                files[#files + 1] = p
            end
        end
    end
    return files
end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    return (text:gsub("\r", ""))
end

-- Every string literal in a Lua file (comments skipped), with its line.
local function literals(src)
    local out, i, n, line = {}, 1, #src, 1
    while i <= n do
        local c = src:sub(i, i)
        if c == "\n" then line = line + 1; i = i + 1
        elseif src:sub(i, i + 1) == "--" then
            local eq = src:match("^%[(=*)%[", i + 2)
            local stop
            if eq then stop = select(2, src:find("]" .. eq .. "]", i + 4 + #eq, true))
            else stop = (src:find("\n", i, true) or n + 1) - 1 end
            stop = stop or n
            local _, nl = src:sub(i, stop):gsub("\n", "")
            line = line + nl
            i = stop + 1
        elseif c == '"' or c == "'" then
            local j, buf = i + 1, {}
            while j <= n do
                local d = src:sub(j, j)
                if d == "\\" then buf[#buf + 1] = src:sub(j, j + 1); j = j + 2
                elseif d == c or d == "\n" then break
                else buf[#buf + 1] = d; j = j + 1 end
            end
            out[#out + 1] = { text = table.concat(buf), line = line }
            i = j + 1
        elseif c == "[" and src:match("^%[=*%[", i) then
            local eq = src:match("^%[(=*)%[", i)
            local s = i + 2 + #eq
            local _, stop = src:find("]" .. eq .. "]", s, true)
            stop = stop or n
            local body = src:sub(s, stop - 2 - #eq)
            out[#out + 1] = { text = body, line = line }
            local _, nl = body:gsub("\n", "")
            line = line + nl
            i = stop + 1
        else
            i = i + 1
        end
    end
    return out
end

-- Old-window ways of naming a place.
local OLD = {
    { " > ", "an old 'Section > Page' path" },
    { "on General%f[%W]", "the old General section" },
    { "the Look page", "the unit frames' Look page, listed as Shared look" },
    { "Same as the Look page", "the unit frames' Look page, listed as Shared look" },
    { "picked in Unit Frames", "the old Unit Frames section" },
}

-- Strings that match a pattern above but are not a place in the options
-- window, each with why.
local ALLOW = {
    ["The quest tracker's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] =
        "the game's own menu",
    ["The loot window's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] =
        "the game's own menu",
    ["The crowd control alert's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] =
        "the game's own menu",
    ["The breath bar's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] =
        "the game's own menu",
    ["The talking head's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] =
        "the game's own menu",
    ["The profile this character uses while the game's controller UI is on (Settings > Gameplay > Gamepad). Turning it on or off asks to switch. With None, it uses the same profile as without it."] =
        "the game's own settings",
    ["controller mode is on; turn it off (Options > Controller), install, then turn it back on"] =
        "the game's own Options window, where its controller mode is switched",
    ["%s:  %s  >  %s"] = "a buff moved from one category to another, not a place",
}

-- Released patch notes say where things were when they came out; they are
-- history, read as such.
local SKIP_FILE = { ["PatchNotes.lua"] = true }

T.test("options words: no shipped string names a place in the old window", function()
    local bad = {}
    for _, path in ipairs(shippedFiles()) do
        local src = not SKIP_FILE[path] and read(path)
        for _, lit in ipairs(src and literals(src) or {}) do
            if not ALLOW[lit.text] then
                for _, o in ipairs(OLD) do
                    if lit.text:find(o[1]) then
                        bad[#bad + 1] = path .. ":" .. lit.line .. " (" .. o[2] .. "): " .. lit.text:sub(1, 120)
                        break
                    end
                end
            end
        end
    end
    T.eq(#bad, 0, "old places:\n  " .. table.concat(bad, "\n  "))
end)

-- ---------------------------------------------------------------------
-- Every "Group › Page · Card" names a group, a page listed in it and a card
-- on that page.
-- ---------------------------------------------------------------------

local ARROW = " \226\128\186 "   -- " › "
local DOT = " \194\183 "         -- " · "

local function known(DUI)
    local O = DUI.Options
    local groups = {}
    for _, g in ipairs(O.GROUPS) do
        local pages = {}
        for _, id in ipairs(g.pages) do
            local page = O.GetPage(id)
            if page then
                local cards = {}
                for _, c in ipairs(page.groups or {}) do
                    if type(c.label) == "string" then cards[#cards + 1] = c.label end
                end
                pages[#pages + 1] = { label = O.PageLabel(id), cards = cards }
            end
        end
        groups[#groups + 1] = { label = g.label, pages = pages }
    end
    return groups
end

local function longestPrefix(s, list, field)
    local best
    for _, x in ipairs(list) do
        local name = field and x[field] or x
        if s:sub(1, #name) == name and (not best or #name > #(field and best[field] or best)) then best = x end
    end
    return best
end

-- Problems with the places a text names, or nil.
local function checkPlaces(text, groups)
    local problems = {}
    local from = 1
    while true do
        local at = text:find(ARROW, from, true)
        if not at then break end
        local before, after = text:sub(1, at - 1), text:sub(at + #ARROW)
        from = at + #ARROW
        if before:match("/dui$") then
            -- "/dui › Group › Page": the next arrow is checked; "/dui › %s" is filled in by code.
            if not after:match("^%%s") and not longestPrefix(after, groups, "label") then
                problems[#problems + 1] = "no group after /dui in: " .. text
            end
        else
            local g
            for _, x in ipairs(groups) do
                if before:sub(-#x.label) == x.label and (not g or #x.label > #g.label) then g = x end
            end
            local page = g and longestPrefix(after, g.pages, "label")
            if not g then
                problems[#problems + 1] = "no group before › in: " .. text
            elseif not page then
                problems[#problems + 1] = "no page of " .. g.label .. " after › in: " .. text
            else
                local rest = after:sub(#page.label + 1)
                if rest:sub(1, #DOT) == DOT then
                    if not longestPrefix(rest:sub(#DOT + 1), page.cards) then
                        problems[#problems + 1] = "no card of " .. page.label .. " after · in: " .. text
                    end
                end
            end
        end
    end
    return #problems > 0 and problems or nil
end

T.test("options words: every place in the page data names a real group, page and card", function()
    local DUI = loadAll()
    local O, groups = DUI.Options, nil
    groups = known(DUI)
    local bad, seen = {}, 0
    local function look(text, where)
        if type(text) ~= "string" then return end
        if text:find(ARROW, 1, true) then seen = seen + 1 end
        for _, p in ipairs(checkPlaces(text, groups) or {}) do bad[#bad + 1] = where .. ": " .. p end
        for _, o in ipairs(OLD) do
            if not ALLOW[text] and text:find(o[1]) then bad[#bad + 1] = where .. " (" .. o[2] .. "): " .. text end
        end
    end
    for _, s in ipairs(O.Sections()) do
        for _, page in ipairs(s.pages) do
            look(page.desc, page.id)
            for _, card in ipairs(page.groups or {}) do
                look(card.desc, page.id .. " / " .. tostring(card.label))
                for _, item in ipairs(card.items or {}) do
                    look(item.desc, page.id .. " / " .. tostring(item.label))
                    if type(item.label) == "string" then look(item.label, page.id) end
                    if type(item.values) == "table" then
                        for _, v in pairs(item.values) do look(v, page.id .. " / " .. tostring(item.label)) end
                    end
                end
            end
        end
    end
    T.truthy(seen > 10, "the page data names places the new way (" .. seen .. ")")
    T.eq(#bad, 0, "\n  " .. table.concat(bad, "\n  "))
end)

T.test("options words: every place in a shipped string names a real group, page and card", function()
    local DUI = loadAll()
    local groups = known(DUI)
    local NOT_A_PLACE = {
        [ARROW] = "the path's own joiner",
        ["[>\226\128\186]"] = "search reads either arrow as a path",
    }
    local bad = {}
    for _, path in ipairs(shippedFiles()) do
        local src = not SKIP_FILE[path] and read(path)
        for _, lit in ipairs(src and literals(src) or {}) do
            if not NOT_A_PLACE[lit.text] then
                for _, p in ipairs(checkPlaces(lit.text, groups) or {}) do
                    bad[#bad + 1] = path .. ":" .. lit.line .. ": " .. p
                end
            end
        end
    end
    T.eq(#bad, 0, "\n  " .. table.concat(bad, "\n  "))
end)

T.test("options words: Options.Where names a page as the window lists it", function()
    local DUI = loadAll()
    local O = DUI.Options
    T.eq(type(O.Where), "function", "Options.Where exists")
    T.eq(O.Where("appearance"), "Look" .. ARROW .. "Appearance")
    T.eq(O.Where("appearance", "Motion"), "Look" .. ARROW .. "Appearance" .. DOT .. "Motion")
    T.eq(O.Where("NPC.window"), "Game windows" .. ARROW .. "NPC window")
    T.eq(O.Where("Bags.bags"), "Bags", "a page named as its group is said once")
    T.eq(O.Where("UnitFrames.colors"), "Unit frames" .. ARROW .. "Shared look", "the name it is listed under")
    T.eq(O.Where("no.such.page"), nil)
    T.eq(DUI.InstallerPages.Where("appearance"), "Look" .. ARROW .. "Appearance", "the setup guide's Change it later")
end)

-- What a /dui command prints.
local function printed(DUI, fn)
    local lines, keep = {}, DUI.Print
    DUI.Print = function(msg) lines[#lines + 1] = tostring(msg) end
    local ok, err = pcall(fn)
    DUI.Print = keep
    if not ok then error(err, 0) end
    return table.concat(lines, "\n")
end

T.test("options words: /dui commands that point at a page name the new place", function()
    local DUI = loadAll()
    local npc = DUI.Npc.Window
    local frame = npc.frame
    npc.frame = nil
    local said = printed(DUI, function() DUI.RunCommand("npc") end)
    npc.frame = frame
    T.truthy(said:find("Game windows" .. ARROW .. "NPC window", 1, true), "/dui npc: " .. said)

    DUI:Set("UnitFrames", "leader.enabled", false)
    said = printed(DUI, function() DUI.RunCommand("leader") end)
    T.truthy(said:find("Unit frames" .. ARROW .. "Leader tools", 1, true), "/dui leader: " .. said)
end)
