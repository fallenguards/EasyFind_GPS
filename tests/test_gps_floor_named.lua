-- The player's carried floor where the client names a floor under it, on
-- Forever's grid in Undercity's Royal Quarter.
local H = require("Harness")
local Inflate = require("Inflate")

local HERE = { 1312.81, 342.79 }
local BATTLEMASTER = { 1263.0, 353.4 }

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    local at = { sub = "", zone = "Undercity", x = HERE[1], y = HERE[2], plans = 0, now = 0 }
    env.GetSubZoneText = function() return at.sub end
    env.GetZoneText = function() return at.zone end
    env.GetLocale = function() return "enUS" end
    env.IsIndoors = function() return false end
    env.debugprofilestop = function() return 0 end
    env.GetTime = function() at.now = at.now + 1 return at.now end
    for _, f in ipairs({ "Walk_EasternKingdoms.lua", "Floors_Forever.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return 0, at.x, at.y end, PlanAgain = function() at.plans = at.plans + 1 end }
    return ns.GPSNav, at
end

local function Length(Nav, at)
    local pts = assert(Nav.Path(0, at.x, at.y, BATTLEMASTER[1], BATTLEMASTER[2]), "a way on foot")
    local len = 0
    for k = 3, #pts, 2 do len = len + math.sqrt((pts[k] - pts[k - 2]) ^ 2 + (pts[k + 1] - pts[k - 1]) ^ 2) end
    return len
end

local tests = {}

function tests.namedLateWhileHeStandsStill_heIsOnTheNamedFloor()
    local Nav, at = Load()
    Nav.TrackTick()
    H.assertTrue(Length(Nav, at) > 1000, "no name yet: the land above, out and in through the sewers")
    at.sub = "Royal Quarter"
    Nav.TrackTick()
    H.assertTrue(Length(Nav, at) < 80, "a few steps to the battlemaster")
    H.assertEq(at.plans, 1, "the route is planned again")
    Nav.TrackTick()
    H.assertEq(at.plans, 1, "once")
end

function tests.keptOverAReload_theLandGivesWayToo()
    local Nav = Load()
    Nav.TrackTick()
    local state = Nav.TrackState()
    local after, now = Load()
    now.sub = "Royal Quarter"
    after.TrackResume(state)
    after.TrackTick()
    after.TrackTick()
    H.assertTrue(Length(after, now) < 80)
end

function tests.walkingOn_theLandGivesWay()
    local Nav, at = Load()
    Nav.TrackTick()
    at.sub, at.x = "Royal Quarter", at.x - 2
    Nav.TrackTick()
    H.assertTrue(Length(Nav, at) < 80)
end

function tests.onTheLandAbove_heStaysThere()
    for _, name in ipairs({ { "", "Tirisfal Glades" }, { "Ruins of Lordaeron", "Undercity" } }) do
        local Nav, at = Load()
        at.sub, at.zone = name[1], name[2]
        Nav.TrackTick()
        Nav.TrackTick()
        H.assertTrue(Nav.TrackHeight(0, at.x, at.y) > 0, name[2] .. ": on the land")
        H.assertEq(at.plans, 0)
    end
end

function tests.onTheNamedFloor_nothingIsPlannedAgain()
    local Nav, at = Load()
    at.sub = "Royal Quarter"
    Nav.TrackTick()
    Nav.TrackTick()
    H.assertTrue(Nav.TrackHeight(0, at.x, at.y) < -50)
    H.assertEq(at.plans, 0)
end

local pass, fail, failures = H.runSuite("GPSFloorNamed", tests)
return { pass = pass, fail = fail, failures = failures }
