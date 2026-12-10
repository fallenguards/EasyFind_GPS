-- Add > Route on a result's right-click: any row with a place joins the
-- trip as its last stop or on the way, or starts a route when none runs
-- ("route between several quest start locations ... very annoying",
-- 2026-12-10).
local H = require("Harness")

local function Read(file)
    local f = assert(io.open(H.Path(file), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Load(opts)
    local src = Read("Trip.lua")
    local at = assert(src:find("-- ==== Add > Route on a result's right-click", 1, true))
    local w = { added = {}, inserted = {}, navigated = {} }
    local GPS = {
        LeadsTo = function(row) return row end,
        CurrentRoute = function() return opts.route end,
    }
    function GPS:NavigateTo(row) w.navigated[#w.navigated + 1] = row end
    local Trip = {
        Add = function(dest) w.added[#w.added + 1] = dest end,
        Insert = function(dest) w.inserted[#w.inserted + 1] = dest end,
    }
    local env = setmetatable({
        ns = { GPS = GPS },
        Trip = Trip,
        L = setmetatable({}, { __index = function(_, k) return k end }),
    }, { __index = _G })
    env._G = env
    assert(load(src:sub(at), "=Trip.lua add route", "t", env))()
    return Trip, w
end

local ROW = { name = "Brother Anton", mapID = 1453, x = 0.5, y = 0.5, questID = 12 }

local tests = {}

function tests.registered_afterTheExtension_withItsIcon()
    local src = Read("GPS.lua")
    local ext = assert(src:find("EasyFind.API.RegisterExtension({", 1, true))
    local add = assert(src:find("EasyFind.API.RegisterAddTarget({", 1, true), "the entry is registered")
    H.assertTrue(add > ext, "after the extension it wears the icon of")
    local def = src:sub(add, assert(src:find("\n})", add, true)))
    H.assertTrue(def:find('extension = "gps"', 1, true) ~= nil)
    H.assertTrue(def:find("GPS:CanNavigate(row)", 1, true) ~= nil, "only rows with a place")
end

function tests.noRoute_theEntryStartsOne()
    local Trip, w = Load({})
    Trip.AddRow(ROW, false)
    H.assertEq(#w.navigated, 1)
    H.assertNil(Trip.AddRows(ROW), "no flyout without a route")
end

function tests.aRowWithNoPlace_nothing()
    local Trip, w = Load({})
    Trip.AddRow({ name = "nowhere" }, false)
    H.assertEq(#w.navigated, 0)
end

function tests.aRouteRunning_lastStopOrOnTheWay()
    local Trip, w = Load({ route = { dest = { name = "Inn" } } })
    Trip.AddRow(ROW, false)
    H.assertEq(w.added[1].name, "Brother Anton", "the entry itself: the last stop")
    H.assertEq(w.added[1].questID, 12, "a quest's id kept for its next steps")
    local rows = Trip.AddRows(ROW)
    H.assertEq(#rows, 2)
    rows[2].onClick()
    H.assertEq(w.inserted[1].name, "Brother Anton", "on the way, before the end")
end

function tests.aRouteFinished_startsAnew()
    local Trip, w = Load({ route = { dest = { name = "Inn" }, arrived = true } })
    Trip.AddRow(ROW, false)
    H.assertEq(#w.navigated, 1)
    H.assertEq(#w.added, 0)
end

local pass, fail, failures = H.runSuite("GPSAddRoute", tests)
return { pass = pass, fail = fail, failures = failures }
