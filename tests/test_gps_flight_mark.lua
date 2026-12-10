-- At a flight master with auto-fly off: the route's next landing ringed on
-- the flight map (its pin, or the classic map's button), gone with the map
-- (2026-12-10).
local H = require("Harness")

local function Stub(name)
    local o = { name = name, shown = false }
    return setmetatable(o, { __index = function(_, k)
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "SetPoint" then return function(self, _, rel) self.anchor = rel end end
        if k == "CreateTexture" or k == "CreateAnimationGroup" or k == "CreateAnimation" then
            return function() return Stub(k) end
        end
        if k == "SetScript" then return function(self, what, fn) self[what] = fn end end
        return function() end
    end })
end

local function Load(opts)
    local f = assert(io.open(H.Path("Flights.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local at = assert(src:find("-- The route's next flight on the flight master's map", 1, true))
    local env = setmetatable({
        ns = { GPS = { NextRide = function() return opts.ride end }, Utils = { RegisterEventIfValid = function() end } },
        Flights = {},
        CreateFrame = function() return Stub("frame") end,
        UIParent = Stub("UIParent"),
        FlightMapFrame = opts.map,
    }, { __index = _G })
    env._G = env
    for k, v in pairs(opts.globals or {}) do env[k] = v end
    assert(load(src:sub(at), "=Flights.lua mark", "t", env))()
    return env.Flights.Mark
end

local LIST = { { nodeID = 20, slotIndex = 3, state = 0 }, { nodeID = 18, slotIndex = 5, state = 1 } }

local tests = {}

function tests.theNextLanding_ringedOnTheFlightMap()
    local pin = { taxiNodeData = { slotIndex = 5, nodeID = 18 } }
    local map = Stub("map")
    map.shown = true
    map.EnumeratePinsByTemplate = function()
        local done = false
        return function() if not done then done = true return pin end end
    end
    local Mark = Load({ ride = { nodeID = 20, toID = 18 }, map = map })
    Mark.Show({}, LIST)
    H.assertTrue(Mark.frame.shown, "the ring shows")
    H.assertTrue(Mark.frame.anchor == pin, "on the landing's pin")
    Mark.Hide()
    H.assertFalse(Mark.frame.shown, "and goes with the map")
end

function tests.theClassicMap_itsButton()
    local button = Stub("TaxiButton5")
    button.shown = true
    local Mark = Load({ ride = { nodeID = 20, toID = 18 }, globals = { TaxiButton5 = button } })
    Mark.Show({}, LIST)
    H.assertTrue(Mark.frame.anchor == button)
end

function tests.noFlightNext_noRing()
    local Mark = Load({ ride = nil })
    Mark.Show({}, LIST)
    H.assertNil(Mark.frame, "nothing made")
end

local pass, fail, failures = H.runSuite("GPSFlightMark", tests)
return { pass = pass, fail = fail, failures = failures }
