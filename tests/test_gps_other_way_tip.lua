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

-- Every suggestion line has an X (2026-12-13: "why do we offer x for some
-- messages but not others?"): put away for this route, and its hint names
-- the setting that turns such lines off.
local function Advice(route, db)
    local env = setmetatable({
        GPS = { StepNear = function() return nil end, AnySurfaceVisible = function() return false end },
        DB = function() return db or {} end, sformat = string.format, EtaText = tostring,
        PlanOtherWays = function() end,
        L = setmetatable({}, { __index = function(_, k) return k .. "(%s)" end }),
    }, { __index = _G })
    local chunk = Cut(Source(), "local function AdviceLines(route)", "\n    return #out > 0 and out or nil\nend\n")
        .. "\nreturn AdviceLines"
    return assert(load(chunk, "=GPS.lua advice lines", "t", env))()(route)
end

local function Route()
    return { total = 600, advice = { pickups = { { id = 7, name = "Tranquillien" } } },
             others = { { way = "walk", total = 660, base = 600 } } }
end

function tests.everyLine_hasAKeyAndItsSwitch()
    local lines = Advice(Route())
    H.assertEq(#lines, 2)
    H.assertEq(lines[1].key, "p7")
    H.assertEq(lines[1].switch, "GPS_SHOW_DETOURS")
    H.assertEq(lines[2].key, "wwalk")
    H.assertEq(lines[2].switch, "GPS_SHOW_OTHER_WAYS")
end

function tests.aLinePutAway_staysAwayForTheRoute()
    local route = Route()
    route.putAway = { p7 = true }
    local lines = Advice(route)
    H.assertEq(#lines, 1, "the pickup gone, the other way kept")
    H.assertEq(lines[1].key, "wwalk")
end

function tests.theX_onEveryLine_putsItAway_andNamesTheSwitch()
    local src = Source()
    local close = Cut(src, "function GPS.TipCloseHint(self)", "\n    return key and 14 or 0\nend\n")
    H.assertTrue(close:find("local key = row.tip and (row.tip.dismiss or row.tip.key)", 1, true) ~= nil, "a flag or a key: an X")
    H.assertTrue(close:find("route.putAway[tip.key] = true", 1, true) ~= nil)
    H.assertTrue(close:find('sformat(L["GPS_NEVER_FMT"], L[switch])', 1, true) ~= nil, "the hint names the setting")
    local lines = Cut(src, "local function AdviceLines(route)", "\n    return #out > 0 and out or nil\nend\n")
    local bare = 0
    for entry in lines:gmatch("out%[#out %+ 1%] = (%b{})") do
        if not (entry:find("key = ", 1, true) or entry:find("dismiss = ", 1, true) or entry:find("report = true", 1, true)) then
            bare = bare + 1
        end
    end
    H.assertEq(bare, 0, "no suggestion line without an X")
end

local pass, fail, failures = H.runSuite("GPSOtherWayTip", tests)
return { pass = pass, fail = fail, failures = failures }
