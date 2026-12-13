-- The hearthstone is never the route's own way: a line under the route
-- offers it when it gets there sooner ("Use Hearthstone? 1 min faster"),
-- put away by the danger line's X, off with its switch (2026-12-05: "there
-- is NO chance this saves 5 minutes", "never offer hearthstone as a
-- mainline option").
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

-- Overland 600 s; by the hearthstone opts.hearth s.
local function Load(opts)
    local src = Source()
    local db = opts.db or {}
    local GPS = { Avoids = function() return {} end, AnySurfaceVisible = function() return true end,
                  HasDungeonTeleports = function() return false end }
    function GPS:BuildStops(_, _, avoid)
        if avoid and avoid.hearth == false then
            return { { kind = "teleport", spellID = 8690, abilityName = "Hearthstone" }, { kind = "travel" } }, opts.hearth
        end
        return { { kind = "travel" } }, 600
    end
    local env = setmetatable({
        GPS = GPS, DB = function() return db end, sformat = string.format,
        EtaText = function(s) return tostring(s) end,
        ns = { GPSJumps = { Any = function() return false end }, GPSRoute = { AVOID_KIND = {} },
               GPSData = { abilities = { { id = 8690, n = "Hearthstone", bind = "hearth" } } } },
        L = setmetatable({}, { __index = function(_, k) return k .. "(%s|%s)" end }),
    }, { __index = _G })
    local chunk = Cut(src, "local OTHER_WAYS = 2", "\n    return \"walk\"\nend\n")
        .. Cut(src, "local function OtherWays(route)", "\n    return ways\nend\n")
        .. Cut(src, "function GPS.UsesHearth(steps)", "\n    return nil\nend\n")
        .. Cut(src, "local function AdviceLines(route)", "\n    return #out > 0 and out or nil\nend\n")
        .. "\nreturn OtherWays, AdviceLines"
    local OtherWays, AdviceLines = assert(load(chunk, "=GPS.lua hearth line", "t", env))()
    local route = { dest = {}, steps = { { kind = "travel" } }, total = 600 }
    route.others = OtherWays(route)
    return route, AdviceLines
end

local function HearthLine(lines)
    for _, line in ipairs(lines or {}) do
        if line.other and line.other.way == "hearth" then return line end
    end
    return nil
end

local tests = {}

function tests.faster_theHearthstoneIsOffered()
    local route, AdviceLines = Load({ hearth = 540 })
    local line = HearthLine(AdviceLines(route))
    H.assertNotNil(line, "a line offers it")
    H.assertTrue(line.text:find("GPS_HEARTH_WAY_FMT(Hearthstone|60)", 1, true) ~= nil, line.text)
    H.assertEq(line.dismiss, "hearthSeen", "put away as the danger line is")
    H.assertEq(line.other.avoid.hearth, false, "taken, the route uses it")
end

function tests.notFaster_noLine()
    local route, AdviceLines = Load({ hearth = 700 })
    H.assertNil(HearthLine(AdviceLines(route)))
end

function tests.putAway_noLine()
    local route, AdviceLines = Load({ hearth = 540 })
    route.hearthSeen = true
    H.assertNil(HearthLine(AdviceLines(route)), "gone once its X was clicked")
end

function tests.switchedOff_noLine()
    local route, AdviceLines = Load({ hearth = 540, db = { gpsHearthTip = false } })
    H.assertNil(HearthLine(AdviceLines(route)))
end

-- Offered with the other ways switched off too: a switch of its own.
function tests.otherWaysOff_theHearthstoneStillOffered()
    local route, AdviceLines = Load({ hearth = 540, db = { gpsShowOtherWays = false } })
    H.assertNotNil(HearthLine(AdviceLines(route)))
end

-- The X sets the tip's flag on the route and draws the surfaces again.
function tests.theX_putsItAwayForTheRoute()
    local src = Source()
    local route, redrawn = {}, 0
    local x
    local env = setmetatable({
        GPS = { RefreshSurfaces = function() redrawn = redrawn + 1 end },
        Route = function() return route end,
        ns = { CreateCloseX = function(parent)
            x = { parent = parent, SetPoint = function() end, SetShown = function(self, v) self.shown = v end,
                  SetScript = function(self, name, fn) self["on" .. name] = fn end, GetParent = function(self) return self.parent end }
            return x
        end, HideHintTooltip = function() end },
    }, { __index = _G })
    assert(load(Cut(src, "function GPS.TipClose(row)", "\n    return key and 14 or 0\nend\n"), "=TipClose", "t", env))()
    local row = { tip = { dismiss = "hearthSeen" }, text = {} }
    H.assertEq(env.GPS.TipClose(row), 14, "room for the X")
    H.assertTrue(x.shown)
    x.onOnClick(x)
    H.assertTrue(route.hearthSeen)
    H.assertEq(redrawn, 1)
    row.tip = {}
    H.assertEq(env.GPS.TipClose(row), 0)
    H.assertFalse(x.shown, "no X on a tip that stays")
end

local pass, fail, failures = H.runSuite("GPSHearthLine", tests)
return { pass = pass, fail = fail, failures = failures }
