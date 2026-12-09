-- A route planned from somewhere else, its start not reached yet (a
-- preview), shows no beacon in the world: one stood over its step while the
-- player was elsewhere ("makes no sense", 2026-12-09). Nothing else follows
-- such a route until its start is reached.
local H = require("Harness")

local function Read(name)
    local fh = assert(io.open(H.Path(name), "rb"))
    local src = fh:read("*a"):gsub("\r\n", "\n")
    fh:close()
    return src
end

local tests = {}

function tests.aPreview_hidesTheBeacon_beforeItIsPlaced()
    local src = Read("WorldPin.lua")
    local s = assert(src:find("local function Update(dt)", 1, true))
    local body = src:sub(s, assert(src:find("\nend\n", s, true)))
    local check = assert(body:find("if GPS and GPS.RouteStart and GPS.RouteStart(route) then\n        frame:Hide()\n"
        .. "        HideFace(host)\n        return", 1, true), "the preview check")
    local placed = assert(body:find("Anchor(host)", 1, true))
    H.assertTrue(check < placed, "checked before the beacon is placed")
end

-- RouteStart: a set start (origin) until the player joins the route there.
function tests.aPreview_isASetStartNotYetJoined()
    local src = Read("GPS.lua")
    local s = assert(src:find("function GPS.RouteStart(route)", 1, true))
    local e = select(2, assert(src:find("\nend\n", s, true)))
    local env = setmetatable({ GPS = {} }, { __index = _G })
    assert(load(src:sub(s, e), "=GPS.lua RouteStart", "t", env))()
    local RouteStart = env.GPS.RouteStart
    H.assertTrue(RouteStart({ origin = { ci = 1 } }) ~= false, "planned from elsewhere")
    H.assertFalse(RouteStart({ origin = { ci = 1 }, joined = true }), "its start reached")
    H.assertFalse(RouteStart({}), "from where the player stands")
end

local pass, fail, failures = H.runSuite("BeaconPreview", tests)
return { pass = pass, fail = fail, failures = failures }
