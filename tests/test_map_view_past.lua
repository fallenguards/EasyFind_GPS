-- The route line drawn past the map's edge stays so while the map shows
-- the same map (/efd mapline, 2026-12-09): asked afresh each frame, a view
-- on the edge of the game's own (another addon's world around it) flipped
-- every few frames, and the walk's part beyond the edge came and went, 70
-- points then 52, twenty times in 47 s.
local H = require("Harness")

local ASHENVALE, KALIMDOR = 1440, 1414

local function Load(reads)
    local f = assert(io.open(H.Path("Preview.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("local viewPast = { map = nil, on = false }", 1, true))
    local e = select(2, assert(src:find("\nend\n", s, true)))
    local k = 0
    local env = setmetatable({
        ns = { MapViewPast = function() k = k + 1 return reads[k] == true end },
    }, { __index = _G })
    return assert(load(src:sub(s, e) .. "\nreturn ViewPast, viewPast", "=Preview.lua ViewPast", "t", env))()
end

local tests = {}

function tests.aViewOnTheEdge_drawsPastItSteadily()
    local ViewPast = Load({ true, false, true, false, false })
    for i = 1, 5 do H.assertTrue(ViewPast(ASHENVALE), "frame " .. i .. " past") end
end

function tests.anotherMap_asksAfresh()
    local ViewPast = Load({ true, false, false })
    H.assertTrue(ViewPast(ASHENVALE))
    H.assertFalse(ViewPast(KALIMDOR), "the continent's view is its own")
    H.assertFalse(ViewPast(KALIMDOR))
end

function tests.theMapClosed_asksAfresh()
    local ViewPast, state = Load({ true, false })
    H.assertTrue(ViewPast(ASHENVALE))
    state.map = nil   -- the map's OnHide
    H.assertFalse(ViewPast(ASHENVALE), "opened again inside the game's own view")
end

function tests.theGamesOwnMap_neverDrawsPast()
    local ViewPast = Load({ false, false, false })
    for _ = 1, 3 do H.assertFalse(ViewPast(ASHENVALE)) end
end

function tests.theDraw_andTheMapsHide_useIt()
    local f = assert(io.open(H.Path("Preview.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find("pen.past = Preview.ViewPast(mapID)", 1, true) ~= nil, "the draw asks the kept answer")
    H.assertTrue(src:find("pen.past = ns.MapViewPast", 1, true) == nil, "never the frame's own reading")
    H.assertTrue(src:find("driver:SetScript(\"OnUpdate\", nil)\n        viewPast.map = nil", 1, true) ~= nil,
        "a closed map forgets it")
end

local pass, fail, failures = H.runSuite("MapViewPast", tests)
return { pass = pass, fail = fail, failures = failures }
