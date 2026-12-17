-- After a login or a reload: the step tracked again when the game holds
-- neither its pin nor its quest.
local H = require("Harness")

local function Load(world)
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("function GPS.RestorePin()", 1, true))
    local e = assert(src:find("\nend\n", s, true))
    local env = setmetatable({
        GPS = {},
        Route = function() return world.route end,
        TrackStep = function(index) world.tracked[#world.tracked + 1] = index end,
        ns = { GPSWorldPin = { Tracked = function() return world.gameTracks end } },
    }, { __index = _G })
    assert(load(src:sub(s, e + 4), "=GPS.lua RestorePin", "t", env))()
    return env.GPS.RestorePin
end

local function World(route, gameTracks)
    return { route = route, gameTracks = gameTracks, tracked = {} }
end

local tests = {}

function tests.thePinGone_theActiveStepIsTrackedAgain()
    local world = World({ active = 3, pin = { 1458, 0.66, 0.01 } }, false)
    Load(world)()
    H.assertEq(#world.tracked, 1)
    H.assertEq(world.tracked[1], 3)
end

function tests.thePinStillTracked_nothingMoves()
    local world = World({ active = 2 }, true)
    Load(world)()
    H.assertEq(#world.tracked, 0)
end

function tests.aRouteLetGoOf_orArrived_keepsThePlayersTracking()
    local world = World({ active = 1, untracked = true }, false)
    Load(world)()
    H.assertEq(#world.tracked, 0, "let go of")
    world.route = { active = 1, arrived = true }
    Load(world)()
    H.assertEq(#world.tracked, 0, "arrived")
end

function tests.noRoute_nothingMoves()
    local world = World(nil, false)
    Load(world)()
    H.assertEq(#world.tracked, 0)
end

function tests.onlyALoginOrReload_asksForIt()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find("if unit or reloading then Utils.SafeAfter(1, GPS.RestorePin) end", 1, true) ~= nil)
end

local pass, fail, failures = H.runSuite("GPSRestorePin", tests)
return { pass = pass, fail = fail, failures = failures }
