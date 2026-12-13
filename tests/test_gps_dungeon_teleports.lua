-- Dungeon teleports (Mythic+, an 8 h cooldown) on retail (2026-12-13, a
-- player: routes "basically always" took one and flew on, even where a
-- portal hub was faster, and nothing turned them off). A route leaves them
-- out as it does the hearthstone, taking one only when nothing else gets
-- there; a line under the route offers one when it saves 2 min or more.
-- Teleports are one setting for a character with one: every one, all but
-- those (the default), none.
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local _, e = src:find(to, s, true)
    return src:sub(s, assert(e, to))
end

---------------------------------------------------------------- the planner

local function fresh()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    local function vec(x, y)
        return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
    end
    env.CreateVector2D = vec
    env.C_Map = {
        GetMapInfo = function(m) return { name = "Map " .. tostring(m) } end,
        GetBestMapForUnit = function() return nil end,
        GetWorldPosFromMapPos = function(m, v) return (m == 2) and 2 or 1, vec(v.x * 10000, v.y * 10000) end,
    }
    env.GetTime = function() return 0 end
    env.IsPlayerSpell = function(id) return id == 424187 end
    H.loadModule("Route.lua", env, ns)
    return ns.GPSRoute
end

local function P(m, x, y)
    return { m = m, x = x, y = y, ci = (m == 2) and 2 or 1, wx = x * 10000, wy = y * 10000 }
end

local PATH = { id = 424187, n = "Path of the Golden Tomb", cd = 28800, cast = 8.806, to = P(2, 0.5, 0.58) }

local function data(portal, abilities)
    return {
        speeds = { run = 7, mount = 10, fly = 20, taxi = 40 },
        nodes = {}, legs = {},
        edges = portal and { { kind = "portal", n = "Portal to Map 2", from = P(1, 0.5, 0.5), to = P(2, 0.5, 0.5), sec = 14 } } or {},
        abilities = abilities or { PATH },
    }
end

local function First(Route, d, avoid)
    local steps = Route:Build({ name = "Over there", mapID = 2, x = 0.5, y = 0.6 },
        { data = d, start = P(1, 0.1, 0.1), faction = "Alliance", canFly = false, groundSpeed = 10, avoid = avoid,
          owns = function() return true end, cooldown = function() return 0 end, advise = false })
    if not steps then return nil end
    for i = 1, #steps do
        if not steps[i].approach then return steps[i].kind end
    end
end

local tests = {}

function tests.aDungeonTeleport_isLeftOutByDefault()
    local Route = fresh()
    H.assertEq(First(Route, data(true), {}), "portal", "the portal walk, not the 8 h cooldown")
end

function tests.everyTeleport_takesIt()
    local Route = fresh()
    H.assertEq(First(Route, data(true), { dungeon = false }), "teleport")
end

function tests.theTeleportsSwitch_leavesItOutToo()
    local Route = fresh()
    H.assertEq(First(Route, data(true), { dungeon = false, teleports = true }), "portal")
end

function tests.aShortCooldownTeleport_isStillTaken()
    local Route = fresh()
    local mage = { id = 3565, n = "Teleport: Darnassus", cd = 1800, cast = 10, to = P(2, 0.5, 0.58) }
    H.assertEq(First(Route, data(true, { mage }), {}), "teleport")
end

-- Voidstorm and Harandar: their only way in the data is a dungeon teleport.
function tests.theOnlyWayThere_isStillTaken()
    local Route = fresh()
    H.assertEq(First(Route, data(false), {}), "teleport")
end

function tests.whatIsADungeonTeleport()
    local Route = fresh()
    H.assertTrue(Route.IsDungeon(PATH))
    H.assertFalse(Route.IsDungeon({ id = 8690, bind = "inn", cd = 28800 }), "the hearthstone's kind")
    H.assertFalse(Route.IsDungeon({ id = 1221360, item = 63206, cd = 14400 }), "an item")
    H.assertFalse(Route.IsDungeon({ id = 3565, cd = 1800 }))
    H.assertTrue(Route.HasDungeon(data(true)), "known")
    H.assertFalse(Route.HasDungeon(data(true, { { id = 1, cd = 28800, to = P(2, 0.5, 0.5) } })), "not known")
end

---------------------------------------------------------------- the setting

local function Levels(db, hasDungeon)
    local src = Read("GPS.lua")
    local GPS, planned = {}, 0
    local env = setmetatable({
        GPS = GPS, DB = function() return db end, Route = function() return nil end,
        ns = { GPSRoute = { HasDungeon = function() return hasDungeon end } },
    }, { __index = _G })
    GPS.PlanAgain = function() planned = planned + 1 end
    local chunk = Cut(src, "function GPS.Avoids()", "\n    return avoid\nend\n")
        .. Cut(src, "GPS.TELEPORT_LEVELS = {", "\n    if ns.GPSAvoidRow then ns.GPSAvoidRow.Refresh() end\nend\n")
    assert(load(chunk, "=GPS.lua teleport levels", "t", env))()
    return GPS, function() return planned end
end

function tests.theLevels_asSaved()
    local db = {}
    local GPS, planned = Levels(db, true)
    H.assertEq(GPS.TeleportLevel(), "some", "the default: all but dungeon teleports")
    GPS.SetTeleportLevel("none")
    H.assertEq(db.gpsAvoid.teleports, true)
    H.assertEq(GPS.TeleportLevel(), "none")
    GPS.SetTeleportLevel("all")
    H.assertNil(db.gpsAvoid.teleports)
    H.assertEq(db.gpsAvoid.dungeon, false)
    H.assertEq(GPS.TeleportLevel(), "all")
    GPS.SetTeleportLevel("some")
    H.assertNil(db.gpsAvoid.dungeon, "the default saves nothing")
    H.assertNil(db.gpsAvoid.teleports)
    H.assertEq(planned(), 3, "each change plans the route again")
    H.assertTrue(GPS.HasDungeonTeleports())
    H.assertFalse(Levels({}, false).HasDungeonTeleports())
end

-- The one Teleports switch saved before: none.
function tests.theOldSwitch_readsAsNone()
    local GPS = Levels({ gpsAvoid = { teleports = true } }, true)
    H.assertEq(GPS.TeleportLevel(), "none")
end

---------------------------------------------------------------- the line

-- Overland 600 s; by the dungeon teleport opts.dungeon s.
local function Offer(opts)
    local src = Read("GPS.lua")
    local db = opts.db or {}
    local GPS = { Avoids = function() return opts.avoid or {} end, AnySurfaceVisible = function() return true end,
                  HasDungeonTeleports = function() return opts.has ~= false end }
    function GPS:BuildStops(_, _, avoid)
        if avoid and avoid.dungeon == false and not avoid.teleports then
            return { { kind = "teleport", spellID = 424187, abilityName = "Path of the Golden Tomb" }, { kind = "travel" } }, opts.dungeon
        end
        return { { kind = "travel" } }, 600
    end
    local env = setmetatable({
        GPS = GPS, DB = function() return db end, sformat = string.format,
        EtaText = function(s) return tostring(s) end,
        ns = { GPSJumps = { Any = function() return false end },
               GPSRoute = { AVOID_KIND = {}, IsDungeon = function(a) return a.cd == 28800 end },
               GPSData = { abilities = { PATH } } },
        L = setmetatable({}, { __index = function(_, k) return k .. "(%s|%s)" end }),
    }, { __index = _G })
    local chunk = Cut(src, "local OTHER_WAYS = 2", "\n    return \"walk\"\nend\n")
        .. Cut(src, "function GPS.TeleportLevel(avoid)", "\n    return \"some\"\nend\n")
        .. Cut(src, "local function OtherWays(route)", "\n    return ways\nend\n")
        .. Cut(src, "function GPS.UsesHearth(steps)", "\n    return nil\nend\n")
        .. Cut(src, "GPS.DUNGEON_SAVE = ", "\n    return nil\nend\n")
        .. Cut(src, "local function AdviceLines(route)", "\n    return #out > 0 and out or nil\nend\n")
        .. "\nreturn OtherWays, AdviceLines"
    local OtherWays, AdviceLines = assert(load(chunk, "=GPS.lua dungeon line", "t", env))()
    local route = { dest = {}, steps = { { kind = "travel" } }, total = 600 }
    if opts.seen then route.dungeonSeen = true end
    route.others = OtherWays(route)
    return route, AdviceLines
end

local function DungeonLine(lines)
    for _, line in ipairs(lines or {}) do
        if line.other and line.other.way == "dungeon" then return line end
    end
    return nil
end

function tests.twoMinutesFaster_theTeleportIsOffered()
    local route, AdviceLines = Offer({ dungeon = 480 })
    local line = DungeonLine(AdviceLines(route))
    H.assertNotNil(line, "a line offers it")
    H.assertTrue(line.text:find("GPS_HEARTH_WAY_FMT(Path of the Golden Tomb|120)", 1, true) ~= nil, line.text)
    H.assertEq(line.dismiss, "dungeonSeen", "put away by its X")
    H.assertEq(line.other.avoid.dungeon, false, "taken, the route uses it")
end

function tests.lessThanTwoMinutes_noLine()
    local route, AdviceLines = Offer({ dungeon = 500 })
    H.assertNil(DungeonLine(AdviceLines(route)))
end

function tests.everyOrNoTeleport_noLine()
    local route, AdviceLines = Offer({ dungeon = 300, avoid = { dungeon = false } })
    H.assertNil(DungeonLine(AdviceLines(route)), "every teleport: the route takes it itself")
    route, AdviceLines = Offer({ dungeon = 300, avoid = { teleports = true } })
    H.assertNil(DungeonLine(AdviceLines(route)), "no teleports: none offered")
end

function tests.noDungeonTeleport_orPutAway_noLine()
    local route, AdviceLines = Offer({ dungeon = 300, has = false })
    H.assertNil(DungeonLine(AdviceLines(route)), "a character without one never hears of them")
    route, AdviceLines = Offer({ dungeon = 300, seen = true })
    H.assertNil(DungeonLine(AdviceLines(route)), "gone once its X was clicked")
end

-- Its own switch, as the hearthstone's: Offer other ways off leaves it.
function tests.itsSwitchOff_noLine()
    local route, AdviceLines = Offer({ dungeon = 300, db = { gpsDungeonTip = false } })
    H.assertNil(DungeonLine(AdviceLines(route)))
    route, AdviceLines = Offer({ dungeon = 300, db = { gpsShowOtherWays = false } })
    H.assertNotNil(DungeonLine(AdviceLines(route)), "other ways off: still offered")
    H.assertEq(DungeonLine(AdviceLines(route)).switch, "GPS_DUNGEON_TIP", "its X names the switch")
end

local pass, fail, failures = H.runSuite("GPSDungeonTeleports", tests)
return { pass = pass, fail = fail, failures = failures }
