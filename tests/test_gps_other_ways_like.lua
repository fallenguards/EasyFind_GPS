-- The other ways are planned as the route is, with the stops the player
-- added, and told against the route planned the same way: "Other way: 9 min
-- shorter without jumping" was the trip without its three added learning
-- stops (Forever, 2026-12-02).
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
    assert(e, to)
    return src:sub(s, e)
end

-- The trip with its stops: 2200 s, a second more without jumping; without
-- its stops 1700 s. The route shown also learned on the way: 2262 s.
local function Load()
    local src = Source()
    local t = { calls = {} }
    local GPS = { Avoids = function() return {} end, AnySurfaceVisible = function() return true end,
                  HasDungeonTeleports = function() return false end }
    function GPS:BuildStops(_, via, avoid, quick)
        t.calls[#t.calls + 1] = { via = via, quick = quick }
        local total = via and 2200 or 1700
        if avoid and avoid.jumps then total = total + 1 end
        return { { kind = "travel" } }, total
    end
    local env = setmetatable({
        GPS = GPS, DB = function() return {} end, sformat = string.format,
        EtaText = function(s) return tostring(s) end,
        ns = { GPSJumps = { Any = function() return true end }, GPSRoute = { AVOID_KIND = {} } },
        L = setmetatable({}, { __index = function(_, k) return k .. "(%s)" end }),
    }, { __index = _G })
    local chunk = Cut(src, "local OTHER_WAYS = 2", "\n    return \"walk\"\nend\n")
        .. Cut(src, "local function OtherWays(route)", "\n    return ways\nend\n")
        .. Cut(src, "function GPS.UsesHearth(steps)", "\n    return nil\nend\n")
        .. Cut(src, "local function AdviceLines(route)", "\n    return #out > 0 and out or nil\nend\n")
        .. "\nreturn OtherWays, AdviceLines"
    t.OtherWays, t.AdviceLines = assert(load(chunk, "=GPS.lua other ways", "t", env))()
    return t
end

local tests = {}

function tests.anAddedStop_isKeptOnEveryOtherWay()
    local t = Load()
    local route = { via = { { id = 20 } }, steps = {}, total = 2262 }
    t.OtherWays(route)
    H.assertTrue(#t.calls >= 2, "the route and a way without jumping")
    for i, c in ipairs(t.calls) do
        H.assertTrue(c.via == route.via, "plan " .. i .. " keeps the stops")
        H.assertTrue(c.quick, "plan " .. i .. " learns nothing on the way")
    end
end

function tests.aWayWithoutJumping_isToldAgainstTheRoutePlannedTheSameWay()
    local t = Load()
    local route = { via = { { id = 20 } }, steps = {}, total = 2262 }
    route.others = t.OtherWays(route)
    local nojump
    for _, w in ipairs(route.others) do if w.way == "nojump" then nojump = w end end
    H.assertNotNil(nojump, "the way without jumping")
    H.assertEq(nojump.total - nojump.base, 1)
    local text
    for _, line in ipairs(t.AdviceLines(route) or {}) do if line.other == nojump then text = line.text end end
    H.assertTrue(text and text:find("GPS_WAY_LONGER_FMT", 1, true) ~= nil, "a second longer, not shorter: " .. tostring(text))
end

local pass, fail, failures = H.runSuite("GPSOtherWaysLike", tests)
return { pass = pass, fail = fail, failures = failures }
