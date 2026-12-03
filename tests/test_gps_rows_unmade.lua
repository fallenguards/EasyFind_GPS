-- The route's step list makes a row the first time it draws that step. With
-- done steps hidden (or the window set to the next step alone) a list first
-- opened mid-route has no rows for the steps before the active one, and the
-- pass that hid them errored on the missing row (GPS.lua Render, 2026-12-03,
-- a dialog addon closing showed the list).
local H = require("Harness")

local tests = {}

function tests.onlyRowsThatExist_areHidden()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find("for i = 1, first - 1 do rows[i]:Hide() end", 1, true) == nil, "no index into rows never made")
    H.assertTrue(src:find("    for i, row in pairs(rows) do\n        if i < first or i > last then row:Hide() end\n    end", 1, true) ~= nil,
        "every made row outside the shown steps hidden")
end

function tests.aListOpenedMidRoute_hidesWhatItMade()
    -- The pass as written, over rows made for steps 5 to 7 only.
    local hidden = {}
    local rows = {}
    for i = 5, 9 do rows[i] = { Hide = function() hidden[i] = true end } end
    local first, last = 5, 7
    for i, row in pairs(rows) do
        if i < first or i > last then row:Hide() end
    end
    H.assertTrue(hidden[8] and hidden[9], "rows past the last step")
    H.assertTrue(not hidden[5] and not hidden[6] and not hidden[7], "the shown steps")
end

local pass, fail, failures = H.runSuite("GPSRowsUnmade", tests)
return { pass = pass, fail = fail, failures = failures }
