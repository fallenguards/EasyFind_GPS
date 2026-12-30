-- A run of many stops in the GPS window (the gps setRun action): the add
-- row's words, the time line and the bar under it.
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.GPS = { fedLines = {}, Ink = function() return { dim = { 0.5, 0.5, 0.5 } } end }
    ns.L = setmetatable({ GPS_RUN_ETA_FMT = "%s, %s away" }, { __index = function(_, k) return k end })
    H.loadModule("Trip.lua", env, ns)
    return ns.GPSTrip, ns, env
end

local function Run(at, of)
    return { text = "Node " .. at .. " of " .. of, at = at, of = of, skipText = "Skip step", skip = function() end,
             stopText = "End run", stop = function() end }
end

local tests = {}

function tests.aRun_needsItsWordsAndHandlers()
    local Trip, ns = Load()
    H.assertNil(ns.GPS.fedLines.gpsBoxBar, "no run yet: the bar has no switch")
    Trip.SetRun(Run(2, 61))
    H.assertTrue(ns.GPS.run ~= nil)
    H.assertTrue(ns.GPS.fedLines.gpsBoxBar)
    for _, field in ipairs({ "text", "skip", "stop", "skipText", "stopText" }) do
        local run = Run(2, 61)
        run[field] = nil
        Trip.SetRun(run)
        H.assertNil(ns.GPS.run, "without " .. field)
    end
    Trip.SetRun(Run(2, 61))
    Trip.SetRun(nil)
    H.assertNil(ns.GPS.run, "cleared")
end

function tests.theTimeLine_saysTheTimeIsToTheNextStop()
    local Trip = Load()
    local route = {}
    H.assertEq(Trip.EtaLine(route, "2 min"), "2 min", "no run: the time as ever")
    Trip.SetRun(Run(14, 61))
    H.assertEq(Trip.EtaLine(route, "2 min"), "Node 14 of 61, 2 min away")
    H.assertEq(Trip.EtaLine(route, ""), "Node 14 of 61", "no time known")
    H.assertEq(Trip.EtaLine({ arrived = true }, ""), "", "arrived: the page's own words")
end

function tests.theBar_fillsWithTheRun_andGoesWithIt()
    local Trip, _, env = Load()
    local function Region()
        local r = {}
        function r:Show() self.shown = true end
        function r:Hide() self.shown = false end
        function r:IsShown() return self.shown end
        function r:SetWidth(w) self.width = w end
        function r:GetWidth() return 200 end
        function r:CreateTexture() return Region() end
        return setmetatable(r, { __index = function() return function() end end })
    end
    env.CreateFrame = Region
    local frame = setmetatable({ eta = { IsShown = function() return true end } }, { __index = { CreateTexture = Region } })
    local route = {}
    Trip.LayRunBar(frame, route)
    H.assertNil(frame.runBar, "no run, no bar made")
    Trip.SetRun(Run(15, 60))
    Trip.LayRunBar(frame, route)
    H.assertEq(frame.runBar.share, 0.25)
    H.assertEq(frame.runBar.fill.width, 50)
    H.assertTrue(frame.runBar:IsShown())
    Trip.SetRun(Run(70, 60))
    Trip.LayRunBar(frame, route)
    H.assertEq(frame.runBar.share, 1, "never past its end")
    Trip.SetRun(nil)
    Trip.LayRunBar(frame, route)
    H.assertFalse(frame.runBar:IsShown())
end

function tests.theAddRow_wearsTheRunsWords_andItsOwnAgain()
    local src = Read("Trip.lua")
    local body = assert(src:match("(function Editor:LayRun%(run%).-\nend\n)"))
    local Editor = {}
    assert(load(body, "=LayRun", "t", { Editor = Editor, L = { GPS_TRIP_ADD = "Add destination", GPS_ALONG = "Search along route" } }))()
    local function Piece()
        return { SetShown = function(self, on) self.shown = on end, SetText = function(self, s) self.text = s end }
    end
    local ed = { ring = Piece(), plus = Piece(), addText = Piece(), alongText = Piece() }
    Editor.LayRun(ed, Run(2, 61))
    H.assertEq(ed.addText.text, "Skip step")
    H.assertEq(ed.alongText.text, "End run")
    H.assertFalse(ed.ring.shown)
    Editor.LayRun(ed, nil)
    H.assertEq(ed.addText.text, "Add destination")
    H.assertEq(ed.alongText.text, "Search along route")
    H.assertTrue(ed.plus.shown)
    H.assertTrue(src:find("if ed.run then return ed.run.skip() end", 1, true) ~= nil)
    H.assertTrue(src:find("if ed.run then return ed.run.stop() end", 1, true) ~= nil)
end

function tests.theAction_isRegistered()
    H.assertTrue(Read("GPS.lua"):find('EasyFind.API.RegisterAction("gps", "setRun"', 1, true) ~= nil)
end

local pass, fail, failures = H.runSuite("GPSRun", tests)
return { pass = pass, fail = fail, failures = failures }
