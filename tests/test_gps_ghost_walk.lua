-- A ghost takes no fall damage: its walk to its corpse drops off any ledge,
-- and the walks after it (walked alive) keep the character's own limit.
local H = require("Harness")
local Inflate = require("Inflate")

local tests = {}

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    for _, f in ipairs({ "Walk_Kalimdor.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    for _, f in ipairs({ "Locales/enUS.lua", "Data_Forever.lua", "Route.lua" }) do H.loadModule(f, env, ns) end
    return ns.GPSRoute, ns.GPSNav
end

-- Thunder Bluff's lift top to its foot: alive round by the ramps, a ghost
-- straight off the mesa.
local TOP_X, TOP_Y, FOOT_X, FOOT_Y = -1197, 30, -1029, -30

function tests.aGhostsWalk_dropsOffTheMesa()
    local Route, Nav = Load()
    Nav.SetDropLimit(50)   -- full health
    local alive = Route.WalkPath(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y)
    local ghost = Route.WalkPath(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y, nil, nil, true)
    H.assertTrue(alive and ghost and ghost.len < alive.len / 2, "the ghost's walk drops straight down")
    H.assertEq(Nav.DropLimit(), 50, "the character's limit back for the walks after")
end

function tests.aGhostsWalk_isReadAsAGhosts()
    local Route, Nav = Load()
    Nav.SetDropLimit(50)
    local ghost = Route.WalkPath(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y, nil, nil, true)
    H.assertEq(Route.WalkPath(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y, true, nil, true), ghost, "read back by the follower")
    H.assertNil(Route.WalkPath(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y, true), "never as the living's walk")
end

-- Every reader of a step's walk passes the corpse step's flag.
function tests.everyStepsWalkReader_passesTheCorpseFlag()
    local function Read(file)
        local f = assert(io.open(H.Path(file), "rb"))
        local src = f:read("*a")
        f:close()
        return src
    end
    H.assertTrue(Read("Follow.lua"):find("walk.ghost = step.corpse", 1, true) ~= nil, "the follower")
    H.assertTrue(Read("Preview.lua"):find("step and step.corpse", 1, true) ~= nil, "the map")
    H.assertTrue(Read("Trip.lua"):find("s.near, s.corpse", 1, true) ~= nil, "the trip's times")
    local gps = Read("GPS.lua")
    local _, n = gps:gsub("step%.near, step%.corpse%)", "")
    H.assertEq(n, 2, "GPS.lua: the off-route check and ThroughDoor")
    H.assertTrue(Read("Route.lua"):find("s.near, s.corpse", 1, true) ~= nil, "the planner's draw")
end

local pass, fail, failures = H.runSuite("GPS ghost walk", tests)
return { pass = pass, fail = fail, failures = failures }
