-- Another way's tooltip shows how it goes, step by step, not only "Click to
-- take this way instead." (2026-12-13: "why would someone ever click the
-- Other way option if they don't even know what it is?").
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local _, e = src:find(to, s, true)
    return src:sub(s, assert(e, to))
end

local function LoadWayLines()
    local GPS = {}
    local env = setmetatable({ GPS = GPS }, { __index = _G })
    local chunk = Cut(Source(), "GPS.WAY_TIP_LINES = ", "\n    return out\nend\n")
    assert(load(chunk, "=GPS.lua way lines", "t", env))()
    return GPS.WayLines, GPS.WAY_TIP_LINES
end

local tests = {}

function tests.theLines_areTheStepsThatDoSomething()
    local WayLines = LoadWayLines()
    local lines = WayLines({ { text = "Go to the flight master", approach = true }, { text = "Fly to Paved in Ash" },
                             { kind = "arrive" } })
    H.assertEq(table.concat(lines, "|"), "Fly to Paved in Ash", "the way to a crossing and textless steps left out")
end

function tests.aLongWay_isCut()
    local WayLines, cap = LoadWayLines()
    local steps = {}
    for i = 1, cap + 3 do steps[i] = { text = "Step " .. i } end
    local lines = WayLines(steps)
    H.assertEq(#lines, cap + 1)
    H.assertEq(lines[cap], "Step " .. cap)
    H.assertEq(lines[cap + 1], "...")
end

-- Every way offered carries its lines, and the tooltip lists them.
function tests.everyWayOffered_carriesItsLines_theTooltipListsThem()
    local src = Source()
    local others = Cut(src, "local function OtherWays(route)", "\n    return ways\nend\n")
    local offered, carried = 0, 0
    for entry in others:gmatch("ways%[#ways %+ 1%] = (%b{})") do
        offered = offered + 1
        if entry:find("lines = GPS.WayLines(steps)", 1, true) then carried = carried + 1 end
    end
    H.assertTrue(offered >= 5, "the ways found: " .. offered)
    H.assertEq(carried, offered, "each with its steps")
    local enter = Cut(src, "local function TipEnter(self)", "\n    GameTooltip:Show()\nend\n")
    H.assertTrue(enter:find("tip.other.lines", 1, true) ~= nil, "the tooltip lists them")
end

local pass, fail, failures = H.runSuite("GPSOtherWayTip", tests)
return { pass = pass, fail = fail, failures = failures }
