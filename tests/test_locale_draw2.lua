-- Half of the languages (the second, fourth, sixth...) drawn on every page.
local D = require("localedraw")

T.test("every language draws the options, the setup guide and test mode (half 2 of 2)", function()
    D.Languages(2)
end)
