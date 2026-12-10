-- Waiting at the dock for the route's boat or zeppelin: shortly before it
-- leaves, a line on screen, a sound and the taskbar flashing, once each
-- departure; nothing away from the dock or with the switch off (2026-12-10).
local H = require("Harness")

local function Load(opts)
    opts = opts or {}
    local f = assert(io.open(H.Path("Boats.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("Boats.ALERT_AT = 30", 1, true))
    local e = select(2, assert(src:find("    Boats.alertTicker = C_Timer.NewTicker(1, Boats.AlertTick)\nend\n", s, true)))
    local w = { lines = {}, sounds = 0, flashes = 0, tickers = 0, cancelled = 0 }
    local step = { route = 7, stop = 1, go = { ci = 0, wx = 100, wy = 100 } }
    w.route = { steps = { step }, active = 1 }
    w.wait = opts.wait or 20
    local Boats = { WaitAt = function() return w.wait end }
    local env = setmetatable({
        Boats = Boats,
        ns = { GPS = { CurrentRoute = function() return w.route end },
               L = setmetatable({}, { __index = function(_, k) return k end }) },
        EasyFind = { db = opts.db or {} },
        Here = function() return 0, opts.x or 110, 100 end,
        NEAR_YD = 300,
        GetServerTime = function() return 1000 end,
        UIErrorsFrame = { AddMessage = function(_, text) w.lines[#w.lines + 1] = text end },
        PlaySound = function() w.sounds = w.sounds + 1 end,
        SOUNDKIT = { RAID_WARNING = 8959 },
        FlashClientIcon = function() w.flashes = w.flashes + 1 end,
        C_Timer = { NewTicker = function()
            w.tickers = w.tickers + 1
            return { Cancel = function() w.cancelled = w.cancelled + 1 end }
        end },
    }, { __index = _G })
    env._G = env
    assert(load(src:sub(s, e), "=Boats.lua alert", "t", env))()
    w.Boats = Boats
    return w
end

local tests = {}

function tests.atTheDock_shortlyBeforeItLeaves_oneAlert()
    local w = Load()
    w.Boats.AlertTick()
    H.assertEq(w.lines[1], "GPS_BOAT_ALERT_FMT", "a line on screen")
    H.assertEq(w.sounds, 1, "a sound")
    H.assertEq(w.flashes, 1, "the taskbar flashing")
    w.Boats.AlertTick()
    H.assertEq(#w.lines, 1, "once for this departure")
end

function tests.noAlert_awayFromTheDock_tooEarly_orSwitchedOff()
    H.assertEq(#Load({ x = 2000 }).lines, 0)
    local far = Load({ x = 2000 })
    far.Boats.AlertTick()
    H.assertEq(#far.lines, 0, "away from the dock")
    local early = Load({ wait = 90 })
    early.Boats.AlertTick()
    H.assertEq(#early.lines, 0, "a minute and a half off")
    local off = Load({ db = { gpsBoatAlert = false } })
    off.Boats.AlertTick()
    H.assertEq(#off.lines, 0, "the switch off")
end

function tests.theWatch_runsOnlyWhileARideStepIsUp()
    local w = Load()
    w.Boats.WatchRide()
    w.Boats.WatchRide()
    H.assertEq(w.tickers, 1, "one watch at a time")
    w.route = nil
    w.Boats.AlertTick()
    H.assertEq(w.cancelled, 1, "no ride step: it stops")
    H.assertNil(w.Boats.alertTicker)
end

local pass, fail, failures = H.runSuite("GPSBoatAlert", tests)
return { pass = pass, fail = fail, failures = failures }
