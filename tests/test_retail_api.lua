-- Every C_ function and every event Daylight UI names exists in retail's API docs,
-- or is on the guarded list with the reason it never runs there.
local stub = require("stub")
local Blizz = require("blizzard")
local GUARDED = dofile("tests/retail_guarded.lua")

-- Function and event names from one game's API docs.
local function docs(game)
    stub.SetGame(game)
    local fns, events = {}, {}
    local api = {}
    function api:AddDocumentationTable(t)
        for _, fn in ipairs(t.Functions or {}) do
            local ns = fn.Namespace or t.Namespace
            if ns and ns ~= "" then fns[ns .. "." .. fn.Name] = true end
        end
        for _, e in ipairs(t.Events or {}) do
            if e.LiteralName then events[e.LiteralName] = true end
        end
    end
    local env = setmetatable({ APIDocumentation = api }, { __index = function() return Blizz.INERT end })
    for file in Blizz.List("", "api/") do
        local chunk = loadfile(Blizz.DIR .. "api/" .. file)
        if chunk then setfenv(chunk, env); pcall(chunk) end
    end
    return fns, events
end

local function shipped()
    local files, seen = {}, {}
    local tocs = { "DaylightUI" }
    for line in io.lines(".pkgmeta") do
        local folder = line:gsub("\r", ""):match("^%s*DaylightUI/(DaylightUI_[%w_]+):")
        if folder then tocs[#tocs + 1] = folder end
    end
    for _, toc in ipairs(tocs) do
        for _, f in ipairs(assert(stub.TocFiles(toc), toc)) do
            if f.path:find("%.lua$") and not f.path:find("Libs/") and not seen[f.path] then
                seen[f.path] = true
                files[#files + 1] = f.path
            end
        end
    end
    return files
end

-- Code without comments (strings stay: event names live in them).
local function code(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a"); f:close()
    s = s:gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\n]*", "")
    return s
end

T.test("retail: every game call and event Daylight UI uses exists in retail's docs, or is on the guarded list", function()
    local forever, foreverEvents = docs("forever")
    local retail, retailEvents = docs("retail")
    T.truthy(next(retail) and next(retailEvents), "retail's docs are fetched (py tools/fetch_blizzard.py --game retail)")
    local missing, used = {}, { functions = {}, events = {} }
    for _, path in ipairs(shipped()) do
        local s = code(path)
        -- Only names Forever's docs know: a table of Daylight UI's own never counts.
        for name in s:gmatch("C_[%w_]+%.[%w_]+") do
            if forever[name] and not retail[name] then
                used.functions[name] = true
                if not GUARDED.functions[name] then missing[#missing + 1] = path .. ": " .. name end
            end
        end
        for name in s:gmatch('"([A-Z][A-Z0-9_]+)"') do
            if foreverEvents[name] and not retailEvents[name] then
                used.events[name] = true
                if not GUARDED.events[name] then missing[#missing + 1] = path .. ": event " .. name end
            end
        end
    end
    stub.SetGame("forever")
    T.eq(#missing, 0, table.concat(missing, "\n", 1, math.min(#missing, 25)))
    -- A guarded name nothing uses any more is taken off the list.
    for kind, list in pairs(GUARDED) do
        for name in pairs(list) do T.truthy(used[kind][name], name .. " is on the guarded list but no longer used") end
    end
end)
