-- Writes CHANGELOG.md from PatchNotes.lua. Run from the repo root:
--   luajit tools/changelog.lua
-- Loaded by the tests too (dofile), which use Render and Load.

local M = {}

local KINDS = { { "new", "New" }, { "changed", "Changed" }, { "fixed", "Fixed" } }
-- Whose game a line is for (its third value, from 3.1 on).
local GAMES = { { "retail", "Retail only" }, { "forever", "Forever only" }, { "both", "Both games" } }

-- One version's lines for one game under New, Changed and Fixed. No game: the
-- lines of older versions, which don't say theirs.
local function addKinds(add, v, game, mark)
    for _, kind in ipairs(KINDS) do
        local first = true
        for _, line in ipairs(v[kind[1]] or {}) do
            if line[3] == game then
                if first then
                    add("")
                    add(mark .. kind[2])
                    first = false
                end
                add("- " .. line[1] .. ": " .. line[2])
            end
        end
    end
end

local function hasGame(v, game)
    for _, kind in ipairs(KINDS) do
        for _, line in ipairs(v[kind[1]] or {}) do if line[3] == game then return true end end
    end
    return false
end

function M.Render(notes)
    local out = {}
    local function add(s) out[#out + 1] = s end
    -- Unreleased lines aren't in the build being uploaded, so leave them out.
    for _, v in ipairs(notes) do
        if v.version == "Unreleased" then goto continue end
        if #out > 0 then add("") end
        add("# DaylightUI " .. v.version)
        if v.summary then
            add("")
            add(v.summary)
        end
        addKinds(add, v, nil, "## ")
        for _, game in ipairs(GAMES) do
            if hasGame(v, game[1]) then
                add("")
                add("## " .. game[2])
                addKinds(add, v, game[1], "### ")
            end
        end
        ::continue::
    end
    return table.concat(out, "\n") .. "\n"
end

-- PatchNotes.lua expects the addon's (name, table) arguments.
function M.Load(path)
    local chunk = assert(loadfile(path or "PatchNotes.lua"))
    local DUI = {}
    chunk("DaylightUI", DUI)
    return DUI.PatchNotes
end

if arg and type(arg[0]) == "string" and string.match(arg[0], "changelog%.lua$") then
    local f = assert(io.open("CHANGELOG.md", "wb"))
    f:write(M.Render(M.Load()))
    f:close()
    print("CHANGELOG.md written")
end

return M
