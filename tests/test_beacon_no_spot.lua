-- The game's marker with no spot (a quest the client places nowhere,
-- Forever, 2026-12-13): the game clears its own face, and the beacon on it
-- stood over the character. Hidden by the game's own test: no screen spot,
-- or a target Invalid or Disabled.
local H = require("Harness")

local function Read(path)
    local f = assert(io.open(H.Path(path), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Load(world)
    local src = Read("WorldPin.lua")
    local s = assert(src:find("local function NoSpot()", 1, true))
    local e = select(2, assert(src:find("WorldPin.NoSpot = NoSpot", s, true)))
    local env = setmetatable({
        WorldPin = {},
        Enum = { NavigationState = { Invalid = 0, Occluded = 1, InRange = 2, Disabled = 3 } },
        C_Navigation = {
            GetTargetState = function() return world.state end,
            HasValidScreenPosition = function() return world.spot end,
        },
    }, { __index = _G })
    assert(load(src:sub(s, e), "=WorldPin.lua NoSpot", "t", env))()
    return env.WorldPin.NoSpot
end

local tests = {}

function tests.aTargetInRange_orBehindAWall_shows()
    local world = { state = 2, spot = true }
    local NoSpot = Load(world)
    H.assertFalse(NoSpot(), "in range")
    world.state = 1
    H.assertFalse(NoSpot(), "occluded: the game shows it dimmed")
end

function tests.noTarget_noScreenSpot_orDisabled_hides()
    local world = { state = 0, spot = true }
    local NoSpot = Load(world)
    H.assertTrue(NoSpot(), "invalid")
    world.state = 3
    H.assertTrue(NoSpot(), "disabled")
    world.state, world.spot = 2, false
    H.assertTrue(NoSpot(), "no screen spot")
end

function tests.update_hidesTheBeaconOnNoSpot()
    local src = Read("WorldPin.lua")
    H.assertTrue(src:find("if NoSpot() or MarkerLeadsElsewhere(current) then\n        frame:Hide()", 1, true) ~= nil)
end

local pass, fail, failures = H.runSuite("BeaconNoSpot", tests)
return { pass = pass, fail = fail, failures = failures }
