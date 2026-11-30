-- A plan that throws (GPS.lua PlanStep): it ran again whole inside the
-- frame it threw in, so a long walk the follower asked for every four
-- seconds, whose search threw each time, was a 200 ms frame each time
-- (Forever, 2026-11-30: "why gps stuttering me").
local H = require("Harness")
local Inflate = require("Inflate")

local function Load()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    local s = assert(src:find("local PLAN_BUDGET_MS", 1, true))
    local _, e = assert(src:find("GPS._planner = Planner", s, true))
    local frame = { SetScript = function(self, _, fn) self.onUpdate = fn end }
    local errors = {}
    local Utils = { ErrorHandler = function(err) errors[#errors + 1] = err end, SafeAfter = function() end,
                    GCStep = function() end }
    local GPS = {}
    local env = setmetatable({
        GPS = GPS, ns = { Utils = Utils }, Utils = Utils, L = {}, sformat = string.format,
        CreateFrame = function() return frame end,
        C_Timer = { NewTicker = function() return { Cancel = function() end } end },
        Refresh = function() end, Route = function() return nil end,
        debugprofilestop = function() return 0 end,
        debugstack = function(co) return debug.traceback(co) end,
    }, { __index = _G })
    assert(load(src:sub(s, e), "=GPS.lua planner", "t", env))()
    return GPS, frame, errors
end

local tests = {}

function tests.aPlanThatThrows_runsAgainInSlices_notInThatFrame()
    local GPS, frame, errors = Load()
    local calls, got = 0, {}
    GPS:Plan(nil, function()
        calls = calls + 1
        coroutine.yield()
        if calls == 1 then error("boom") end
        return "steps"
    end, function(steps) got[#got + 1] = steps or false end, true)
    frame.onUpdate()
    H.assertEq(calls, 1, "not run again inside the frame it threw in")
    H.assertEq(#got, 0, "not done yet")
    H.assertTrue(GPS:IsPlanning(), "its second run waits for the next frame")
    frame.onUpdate()
    H.assertEq(calls, 2, "run again, a slice a frame")
    frame.onUpdate()
    H.assertEq(got[1], "steps", "the second run's answer")
    H.assertTrue(not GPS:IsPlanning())
    H.assertEq(#errors, 1, "the throw reported once")
end

function tests.aPlanThatThrowsTwice_endsWithNothing()
    local GPS, frame, errors = Load()
    local calls, got = 0, {}
    GPS:Plan(nil, function()
        calls = calls + 1
        error("boom")
    end, function(steps) got[#got + 1] = steps or false end, true)
    frame.onUpdate()
    H.assertEq(calls, 2, "run twice, never a third time")
    H.assertEq(#got, 1, "done once")
    H.assertEq(got[1], false, "with nothing")
    H.assertTrue(not GPS:IsPlanning())
    H.assertEq(frame.onUpdate, nil, "the planner rests")
    H.assertEq(#errors, 2, "both throws reported")
end

function tests.theReport_carriesThePlansOwnStack()
    local GPS, _, errors = Load()
    GPS:Plan(nil, function() error("boom") end, function() end, true)
    H.assertTrue(errors[1]:find("boom", 1, true) ~= nil, "the error")
    H.assertTrue(errors[1]:find("stack traceback", 1, true) ~= nil, "where in the plan it threw: " .. errors[1])
end

function tests.aNewPlan_getsItsOwnSecondRun()
    local GPS, frame = Load()
    GPS:Plan(nil, function() error("first plan") end, function() end, true)
    local calls, got = 0, nil
    GPS:Plan(nil, function()
        calls = calls + 1
        if calls == 1 then error("second plan") end
        return "b"
    end, function(steps) got = steps end, true)
    frame.onUpdate()
    H.assertEq(got, "b", "the plan that took over ran again after its own throw")
end

-- The client's decompression error names nothing: the walk grid's says
-- which string it could not unpack.
function tests.aStringTheClientCannotUnpack_isNamed()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64,
                           DecompressString = function() error("DecompressString(): internal decompression error", 0) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    for _, f in ipairs({ "Walk_Kalimdor.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    local ok, err = pcall(ns.GPSNav.Walk, 1, 1676.25, -4313.45, 1676.3, -4290.0)
    H.assertTrue(not ok, "the walk throws")
    H.assertTrue(err:find("internal decompression error", 1, true) ~= nil, "the client's own words: " .. tostring(err))
    H.assertTrue(err:find("%(%d+ bytes, [%w+/=]+%)") ~= nil, "and the string: " .. tostring(err))
end

local pass, fail, failures = H.runSuite("GPSPlanThrows", tests)
return { pass = pass, fail = fail, failures = failures }
