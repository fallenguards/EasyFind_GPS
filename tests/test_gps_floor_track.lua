-- The player's floor carried by where he walked (Nav.Track), on the shipped
-- Forever grid at Orgrimmar's flight tower (2026-12-05, /efd startfloor and
-- /efd floortrack on his account). The grid's squares carry no height: at
-- the stairwell's edge the square holds only the spiral's floors below the
-- deck, and with nothing known of his way the walk to Doras set out on the
-- spiral and wound round it.
local H = require("Harness")
local Inflate = require("Inflate")

local DORAS = { 1676.1, -4313.2 }     -- the flight master, on the deck
local EDGE = { 1673.2, -4331.2 }      -- on the deck at the stairwell's edge: the square is the stairwell's
local TOP = { 1670.2, -4328.8 }       -- the deck a square back from the edge

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "Valley of Strength" end
    env.GetZoneText = function() return "Orgrimmar" end
    env.GetLocale = function() return "enUS" end
    env.IsIndoors = function() return false end
    for _, f in ipairs({ "Walk_Kalimdor.lua", "Floors_Forever.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    return ns.GPSNav, ns
end

local function Length(Nav, from)
    local pts = Nav.Path(1, from[1], from[2], DORAS[1], DORAS[2])
    H.assertNotNil(pts, "a way on foot")
    local len = 0
    for k = 3, #pts, 2 do len = len + math.sqrt((pts[k] - pts[k - 2]) ^ 2 + (pts[k + 1] - pts[k - 1]) ^ 2) end
    return len
end

-- Walks across the top to (x, y), a yard a step as the client feeds him.
local function WalkTo(Nav, from, to)
    local n = math.ceil(math.max(math.abs(to[1] - from[1]), math.abs(to[2] - from[2])))
    for k = 0, n do
        Nav.Track(1, from[1] + (to[1] - from[1]) * k / n, from[2] + (to[2] - from[2]) * k / n)
    end
end

local tests = {}

function tests.withoutHisWay_theEdgeReadsAsTheSpiral()
    local len = Length(Load(), EDGE)
    H.assertTrue(len > 100, ("no tracking: the square's highest floor, the spiral: %.0f yd"):format(len))
end

function tests.walkedOntoTheStairwellsEdge_heStaysOnTheDeck()
    local Nav = Load()
    WalkTo(Nav, TOP, EDGE)
    local len = Length(Nav, EDGE)
    H.assertTrue(len < 40, ("from the edge straight to Doras: %.0f yd for 18 straight"):format(len))
end

-- Up from the ground the way the GPS leads, then across the top to the edge.
function tests.upTheTowerFromTheGround_thenToTheEdge_heIsOnTheDeck()
    local Nav = Load()
    local BELOW = { 1676.3, -4290.0 }   -- the ground west of the tower
    Nav.Track(1, BELOW[1], BELOW[2])
    local pts = Nav.Path(1, BELOW[1], BELOW[2], DORAS[1], DORAS[2])
    H.assertNotNil(pts, "a way up")
    local up = 0
    for k = 3, #pts, 2 do up = up + math.sqrt((pts[k] - pts[k - 2]) ^ 2 + (pts[k + 1] - pts[k - 1]) ^ 2) end
    H.assertTrue(up > 60, ("the way up, not a straight line: %.0f yd"):format(up))
    for k = 3, #pts, 2 do WalkTo(Nav, { pts[k - 2], pts[k - 1] }, { pts[k], pts[k + 1] }) end
    WalkTo(Nav, DORAS, EDGE)
    local len = Length(Nav, EDGE)
    H.assertTrue(len < 40, ("from the edge straight to Doras: %.0f yd"):format(len))
end

-- Off the deck's side to the ground, the way he jumped (/efd floortrack,
-- 2026-12-05 13:12:03 to 13:12:07, a fix every fifth of a second or so).
local JUMP = { { 1668.0, -4331.8 }, { 1665.4, -4330.7 }, { 1658.8, -4328.3 }, { 1656.1, -4329.2 }, { 1655.1, -4330.1 },
               { 1653.3, -4332.4 }, { 1653.5, -4335.6 }, { 1653.9, -4339.9 }, { 1654.4, -4344.1 }, { 1654.8, -4346.9 } }

function tests.offTheDecksSide_heIsOnTheGround()
    local Nav = Load()
    WalkTo(Nav, TOP, JUMP[1])
    for i = 2, #JUMP do WalkTo(Nav, JUMP[i - 1], JUMP[i]) end
    local len = Length(Nav, JUMP[#JUMP])
    H.assertTrue(len > 60, ("on the ground, the way back up: %.0f yd"):format(len))
end

function tests.aReloadWhereHeStood_keepsHisFloor()
    local Nav = Load()
    WalkTo(Nav, TOP, EDGE)
    local state = Nav.TrackState()
    H.assertNotNil(state, "his floor to keep")
    local after = Load()
    after.TrackResume(state)
    after.Track(1, EDGE[1], EDGE[2])
    H.assertTrue(Length(after, EDGE) < 40, "back on the deck after the reload")
end

function tests.aKeptFloorElsewhere_isNotTaken()
    local Nav = Load()
    WalkTo(Nav, TOP, EDGE)
    local state = Nav.TrackState()
    state.y = state.y + 50
    local after = Load()
    after.TrackResume(state)
    after.Track(1, EDGE[1], EDGE[2])
    H.assertTrue(Length(after, EDGE) > 100, "kept 50 yd off: the floor as without him")
end

function tests.aMoveTooFarToFollow_takesTheFloorAsWithoutHim()
    local Nav = Load()
    WalkTo(Nav, TOP, EDGE)
    Nav.Track(1, EDGE[1] + 200, EDGE[2])
    Nav.Track(1, EDGE[1], EDGE[2])
    H.assertTrue(Length(Nav, EDGE) > 100, "a teleport's gap: no way followed")
end

-- A lift carries him between floors no link joins: beside one his floor
-- is not carried, the lift rooms' own rules decide (Undercity's).
function tests.besideALift_hisFloorIsNotCarried()
    local Nav, ns = Load()
    ns.GPSData = { edges = { { kind = "elevator", from = { ci = 1, wx = EDGE[1], wy = EDGE[2] - 6 },
                                                  to = { ci = 1, wx = EDGE[1], wy = EDGE[2] + 6 } } } }
    WalkTo(Nav, TOP, EDGE)
    H.assertTrue(Length(Nav, EDGE) > 100, "at the lift: the floor as without him")
end

local pass, fail, failures = H.runSuite("GPSFloorTrack", tests)
return { pass = pass, fail = fail, failures = failures }
