-- TomTom.lua: directions to the waypoint TomTom's arrow is on, and a
-- TomTom waypoint where a route of the GPS's own ends.
local H = require("Harness")

local function Load(opts)
    opts = opts or {}
    local f = assert(io.open(H.Path("TomTom.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local w = { on = {}, later = {}, went = {}, cleared = 0, db = opts.db or {}, alpha = 1, mouse = true, removed = {} }
    local function Fire(name, ...) w.on[name](...) end
    local GPS = {
        CurrentRoute = function() return w.route end,
        IsPlanning = function() return w.planning == true end,
        Clear = function()
            w.cleared = w.cleared + 1
            Fire("routeCleared")
            w.route = nil
        end,
    }
    function w.Go(dest)
        w.route = { dest = dest, steps = { {} } }
        Fire("routeStarted", dest)
        GPS.TomTom.Fade()
    end
    local arrow = {
        SetAlpha = function(_, a) w.alpha = a end,
        EnableMouse = function(_, on) w.mouse = on end,
    }
    local T = { db = { profile = { arrow = { alpha = 0.8 } } }, list = {} }
    function T:SetCrazyArrow(uid) self.active = uid end
    function T:IsCrazyArrowEmpty() return self.active == nil end
    function T:RemoveWaypoint(uid)
        w.removed[#w.removed + 1] = uid
        if self.active == uid then self.active = nil end
    end
    function T:ClearCrazyArrowPoint() self.active = nil end
    function T:AddWaypoint(m, x, y, o)
        if w.existing then return w.existing end
        local uid = { m, x, y, title = o.title, from = o.from }
        if o.crazy then self:SetCrazyArrow(uid) end
        return uid
    end
    local env
    env = setmetatable({
        EasyFind = { db = w.db, _ns = {
            GPS = GPS, L = setmetatable({}, { __index = function(_, k) return k end }),
            GPSMapClick = { PointName = function() return "spot" end },
            Utils = { SafeAfter = function(_, fn) w.later[#w.later + 1] = fn end,
                      OffOrNil = function(on) if on then return nil end return false end },
        }, API = {
            On = function(_, name, fn) w.on[name] = fn end,
            HasAction = function(id, name) return name == "leads" and opts.leads and opts.leads[id] ~= nil or false end,
            CallAction = function(id, name, dest, o)
                if name == "leads" then return opts.leads[id] end
                w.went[#w.went + 1] = { dest = dest, opts = o }
                w.Go(dest)
            end,
        } },
        C_AddOns = { IsAddOnLoaded = function() return opts.absent ~= true end },
        TomTom = T, TomTomCrazyArrow = arrow,
        hooksecurefunc = function(t, name, fn)
            local old = t[name]
            t[name] = function(...)
                local r = old(...)
                fn(...)
                return r
            end
        end,
        CreateFrame = function()
            return { SetScript = function(_, _, fn) w.onEvent = fn end, RegisterEvent = function() end,
                     UnregisterAllEvents = function() w.quiet = true end }
        end,
    }, { __index = _G })
    assert(load(src, "=TomTom.lua", "t", env))("EasyFind_GPS", {})
    function w.Run()
        for _ = 1, 6 do
            local due = w.later
            w.later = {}
            for _, fn in ipairs(due) do fn() end
        end
    end
    w.T, w.Link, w.GPS, w.arrow = T, GPS.TomTom, GPS, arrow
    w.onEvent(nil, "PLAYER_ENTERING_WORLD")
    w.Run()
    return w
end

local FOLLOW = function() return { gpsFollowTomTom = true } end
local function Way(x, from) return { 1, x, 0.5, title = "Way " .. x .. "\nmore", from = from } end

local tests = {}

function tests.offByDefault_nothingHappens()
    local w = Load()
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(#w.went, 0)
    w.Go({ name = "Inn", mapID = 1, x = 0.3, y = 0.3 })
    H.assertNil(w.Link.own, "nothing sent")
    H.assertEq(w.alpha, 1)
end

function tests.follow_leadsToTheArrowsWaypoint_theLastOfMany()
    local w = Load({ db = FOLLOW() })
    for i = 1, 5 do w.T:SetCrazyArrow(Way(i / 10)) end
    w.Run()
    H.assertEq(#w.went, 1, "one route for a batch")
    H.assertEq(w.went[1].dest.x, 0.5)
    H.assertEq(w.went[1].dest.name, "Way 0.5", "the title's first line")
    H.assertEq(w.went[1].opts.quiet, true)
end

function tests.turnedOn_takesTheWaypointAlreadyThere()
    local w = Load()
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    w.db.gpsFollowTomTom = true
    w.Link.Changed()
    w.Run()
    H.assertEq(#w.went, 1)
end

function tests.ownRoute_isReachedFirst()
    local w = Load({ db = FOLLOW() })
    w.Go({ name = "Inn", mapID = 1, x = 0.3, y = 0.3 })
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(#w.went, 0)
    w.route.arrived = true
    w.on.arrived()
    w.Run()
    H.assertEq(#w.went, 1, "then TomTom's")
end

-- A route the quest followed started by itself makes way for TomTom's, and
-- does not bring back one put away.
function tests.followedQuestsRoute_makesWay()
    local w = Load({ db = FOLLOW() })
    w.Go({ name = "Quest", mapID = 1, x = 0.9, y = 0.9, leader = "quest" })
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(w.route.dest.x, 0.1, "TomTom's waypoint comes first")
    w.GPS.Clear()
    w.Run()
    w.Go({ name = "Quest", mapID = 1, x = 0.9, y = 0.9, leader = "quest" })
    w.Link.Changed()
    w.Run()
    H.assertEq(w.route.dest.x, 0.9, "put away: the quest again")
end

function tests.removed_endsTheRoute_andTheNextIsFollowed()
    local w = Load({ db = FOLLOW() })
    local a = Way(0.1)
    w.T:SetCrazyArrow(a)
    w.Run()
    w.T:RemoveWaypoint(a)
    w.Run()
    H.assertEq(w.cleared, 1)
    w.T:SetCrazyArrow(Way(0.2))
    w.Run()
    H.assertEq(#w.went, 2)
end

function tests.putAwayByThePlayer_staysAway()
    local w = Load({ db = FOLLOW() })
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    w.GPS.Clear()
    w.Run()
    H.assertEq(#w.went, 1)
end

function tests.afterAReload_theSameWaypointIsNotPlannedAgain_norClearedWithoutOne()
    local w = Load({ db = FOLLOW() })
    w.route = { dest = { mapID = 1, x = 0.1, y = 0.5, leader = "tomtom" }, steps = { {} } }
    w.Link.Later()
    w.Run()
    H.assertEq(w.cleared, 0, "no waypoint yet")
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(#w.went, 0)
end

function tests.corpseAndALeadingExtensionsWaypoint_areLeftAlone()
    local w = Load({ db = FOLLOW(), leads = { polestar = true } })
    local corpse = Way(0.1)
    corpse.corpse = true
    w.T:SetCrazyArrow(corpse)
    w.Run()
    w.T:SetCrazyArrow(Way(0.2, "Polestar"))
    w.Run()
    H.assertEq(#w.went, 0)
    w = Load({ db = FOLLOW(), leads = { polestar = false } })
    w.T:SetCrazyArrow(Way(0.2, "Polestar"))
    w.Run()
    H.assertEq(#w.went, 1, "its extension not leading")
    w = Load({ db = FOLLOW(), leads = { restedxp = true } })
    local step = Way(0.2, "?")
    step.source = "RXPGuides"
    w.T:SetCrazyArrow(step)
    w.Run()
    w.T:SetCrazyArrow(Way(0.3, "RXPGuides"))
    w.Run()
    H.assertEq(#w.went, 0, "a guide's step, by source or from")
end

function tests.tomTomsArrow_isHiddenOnTheWay_andBackAfter()
    local w = Load({ db = FOLLOW() })
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(w.alpha, 0)
    H.assertEq(w.mouse, false)
    w.arrow:EnableMouse(true)
    w.arrow:SetAlpha(1)
    H.assertEq(w.alpha, 0, "kept hidden")
    H.assertEq(w.mouse, false, "and out of the mouse's way")
    w.GPS.Clear()
    w.Run()
    H.assertEq(w.alpha, 0.8, "its own alpha")
    H.assertEq(w.mouse, true)
    w = Load({ db = { gpsFollowTomTom = true, gpsHideTomTomArrow = false } })
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(w.alpha, 1, "kept by its setting")
    w = Load({ db = { gpsFollowTomTom = true, gpsArrow = false } })
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(w.alpha, 1, "no GPS arrow in its place")
end

function tests.send_putsAWaypointAtTheEnd_andTakesItBack()
    local w = Load({ db = { gpsSendTomTom = true } })
    w.Go({ name = "Inn", mapID = 1, x = 0.3, y = 0.3 })
    local own = w.Link.own
    H.assertEq(own[2], 0.3)
    H.assertEq(own.title, "Inn")
    w.Go({ name = "Bank", mapID = 1, x = 0.4, y = 0.3 })
    H.assertEq(w.removed[1], own, "a new route's in its place")
    H.assertEq(w.Link.own[2], 0.4)
    w.GPS.Clear()
    w.Run()
    H.assertNil(w.Link.own)
    H.assertEq(#w.removed, 2)
end

function tests.send_neverRemovesAnothersWaypoint()
    local w = Load({ db = { gpsSendTomTom = true } })
    w.existing = Way(0.3, "Other")
    w.Go({ name = "Inn", mapID = 1, x = 0.3, y = 0.5 })
    w.GPS.Clear()
    w.Run()
    H.assertEq(#w.removed, 0)
end

function tests.bothOn_neverSetEachOtherOff()
    local w = Load({ db = { gpsSendTomTom = true, gpsFollowTomTom = true } })
    w.Go({ name = "Inn", mapID = 1, x = 0.3, y = 0.3 })
    w.Run()
    H.assertEq(#w.went, 0, "its own waypoint is not followed")
    w.GPS.Clear()
    w.Run()
    H.assertEq(#w.went, 0)
    w.T:SetCrazyArrow(Way(0.1))
    w.Run()
    H.assertEq(#w.went, 1)
    H.assertNil(w.Link.own, "TomTom's own waypoint is not sent back")
end

function tests.withoutTomTom_noRowsAndNoWatch()
    local w = Load({ absent = true })
    H.assertEq(w.quiet, true)
    local n = 0
    w.Link.AddRows(function() n = n + 1 end)
    H.assertEq(n, 0)
    w = Load()
    w.Link.AddRows(function(key)
        n = n + 1
        H.assertEq(key, w.Link.ROWS[n])
    end)
    H.assertEq(n, 3)
end

local pass, fail, failures = H.runSuite("GPSTomTom", tests)
return { pass = pass, fail = fail, failures = failures }
