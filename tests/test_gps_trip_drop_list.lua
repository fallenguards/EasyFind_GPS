-- The trip editor's finds under its field (the GPS page beside the map)
-- draw with the place list the window shows: icons and each place's map,
-- scrolling past eight rows, never rows of their own (2026-12-05: no icons there, and a row showed
-- its raw category key "prof_blacksmithing" where its place belongs).
local H = require("Harness")

local function Source(name)
    local f = assert(io.open(H.Path(name), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local tests = {}

function tests.theDropdown_isThePlaceList()
    local src = Source("Trip.lua")
    H.assertTrue(src:find("ed.dropList = ns.PlaceList.New(dropChild", 1, true) ~= nil, "the place list under the field")
    H.assertNil(src:find("DropRow", 1, true), "rows of its own")
    H.assertNil(src:find("r.category", 1, true), "a category key as a row's place")
    local draw = assert(src:match("function Editor:ShowHits%(results, secs, query%)(.-)\nend\n"))
    H.assertTrue(draw:find("ns.PlaceList.FlatEntries(routable)", 1, true) ~= nil, "the places the route can reach")
end

-- Past eight rows it scrolls, as the window's list does, never a page cut
-- with "Show more" after eight ("why is there a show x more instead of a scroll?").
function tests.theDropdown_scrollsPastEightRows()
    local src = Source("Trip.lua")
    H.assertTrue(src:find("Utils.CreateMinimalScrollBar(dropScroll, dropScroll)", 1, true) ~= nil, "the thin bar")
    H.assertNil(src:find("page = ", 1, true), "a page of its own")
    local draw = assert(src:match("function Editor:DrawDrop%(%)(.-)\nend\n"))
    H.assertTrue(draw:find("DROP_ROWS * list:Scaled(", 1, true) ~= nil, "a view DROP_ROWS rows tall")
end

local pass, fail, failures = H.runSuite("GPSTripDropList", tests)
return { pass = pass, fail = fail, failures = failures }
