-- Directions that follow quests: a key to the focused quest, the quest the
-- player tracks followed as the setting says (Always keeps directions on
-- it), and a quest's route going on to its next step as each objective is
-- done (a player's ask in Discord, 2026-12-10: "set a hotkey to
-- automatically route to your focussed quest").
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("QuestDirections.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

-- opts and the world w share one table of state a test may change:
-- superTracked, watched, questieFocus, loading, gone (quests out of the
-- log), complete, noPlace (quests with nowhere to go), planning.
local function Load(opts)
    opts = opts or {}
    local src = Source()
    local at = assert(src:find("-- ==== following quests", 1, true))
    local stop = src:find("\n-- ====", at + 1, true)
    local chunk = src:sub(at, stop or #src)
    local w = { navigated = {}, errors = {}, later = {}, route = opts.route, on = {}, actions = {}, events = {}, state = opts }
    local objectives = opts.objectives or {}
    local GPS = { CurrentRoute = function() return w.route end, IsPlanning = function() return opts.planning == true end }
    local questie = { questDestination = opts.questie }
    if opts.questieFocus ~= nil then questie.focusedQuest = function() return opts.questieFocus end end
    if opts.loading ~= nil then questie.loading = function() return opts.loading end end
    local env = setmetatable({
        GPS = GPS,
        EasyFind = { db = opts.db or {}, API = {
            HasAction = function(id, name) return id == "questie" and questie[name] ~= nil end,
            CallAction = function(_, name, ...) return questie[name](...) end,
            On = function(_, name, fn) w.on[name] = fn end,
            RegisterAction = function(_, name, fn) w.actions[name] = fn end,
        } },
        QL = {
            IsOnQuest = function(id) return not (opts.gone and opts.gone[id]) end,
            GetNumQuestWatches = function() return #(opts.watched or {}) end,
            GetQuestIDForQuestWatchIndex = function(i) return (opts.watched or {})[i] end,
            IsComplete = function(id) return (opts.complete or {})[id] == true end,
            GetQuestObjectives = function() return objectives end,
        },
        C_SuperTrack = { GetSuperTrackedQuestID = function() return opts.superTracked or 0 end },
        Destination = function(id)
            if opts.noPlace and opts.noPlace[id] then return nil end
            return { name = "game " .. id, mapID = 1, x = 0.5, y = 0.5, questID = id }
        end,
        Navigate = function(dest, o) w.navigated[#w.navigated + 1] = { dest = dest, opts = o } end,
        L = setmetatable({}, { __index = function(_, k) return k end }),
        Utils = {
            SafeAfter = function(_, fn) w.later[#w.later + 1] = fn end,
            RegisterEventIfValid = function(_, event) w.events[event] = true return true end,
        },
        CreateFrame = function() return { SetScript = function(_, _, fn) w.onEvent = fn end } end,
        UIErrorsFrame = { AddMessage = function(_, text) w.errors[#w.errors + 1] = text end },
    }, { __index = _G })
    env._G = env
    assert(load(chunk, "=QuestDirections.lua follow", "t", env))()
    w.GPS, w.env, w.objectives = GPS, env, objectives
    return w
end

local function RunLater(w)
    local due = w.later
    w.later = {}
    for _, fn in ipairs(due) do fn() end
end

local ALWAYS = { gpsFollowQuest = "always" }
local IDLE = { gpsFollowQuest = "idle" }

local tests = {}

function tests.focused_theTrackedQuestElseTheTrackersFirst()
    H.assertEq(Load({ superTracked = 77, watched = { 5 } }).GPS.FocusedQuest(), 77, "the quest with the arrow")
    H.assertEq(Load({ watched = { 5, 6 } }).GPS.FocusedQuest(), 5, "else the tracker's first")
    H.assertNil(Load({}).GPS.FocusedQuest(), "none tracked")
end

-- A running route takes the game's arrow for its own steps: the quest
-- picked before it is still the one followed.
function tests.focused_staysOnThePick_whileARouteHasTheArrow()
    local w = Load({ superTracked = 7, watched = { 5 } })
    H.assertEq(w.GPS.FocusedQuest(), 7)
    w.state.superTracked = 0
    H.assertEq(w.GPS.FocusedQuest(), 7, "the arrow gone to a route's step: the pick stays")
    w.state.gone = { [7] = true }
    H.assertEq(w.GPS.FocusedQuest(), 5, "turned in: the tracker's first")
end

function tests.focused_aQuestIconAtARoutesStep_isNoPick()
    local w = Load({ superTracked = 7, watched = { 5 } })
    H.assertEq(w.GPS.FocusedQuest(), 7)
    w.route = { dest = { questID = 7 }, questTracked = 9 }
    w.state.superTracked = 9
    H.assertEq(w.GPS.FocusedQuest(), 7, "the route lit a quest standing at its step's end")
    w.route.questTracked = 7
    w.state.superTracked = 7
    H.assertEq(w.GPS.FocusedQuest(), 7, "its own quest on its last step")
end

function tests.focused_questiesFocus_whenItChanges()
    local w = Load({ questieFocus = 4, watched = { 5 } })
    H.assertEq(w.GPS.FocusedQuest(), 4, "the quest focused in Questie's tracker")
    w.state.superTracked = 7
    H.assertEq(w.GPS.FocusedQuest(), 7, "the game's arrow put on another")
    w.state.superTracked = 0
    H.assertEq(w.GPS.FocusedQuest(), 7, "the old focus takes nothing back")
    w.state.questieFocus = 6
    H.assertEq(w.GPS.FocusedQuest(), 6, "a new focus is a pick")
end

function tests.focused_directionsAskedToAQuest_makeItTheOneFollowed()
    local w = Load({ watched = { 5 } })
    H.assertEq(w.GPS.FocusedQuest(), 5)
    w.on.routeStarted({ name = "another", questID = 8 })
    H.assertEq(w.GPS.FocusedQuest(), 8)
    w.on.routeStarted({ name = "an inn" })
    H.assertEq(w.GPS.FocusedQuest(), 8, "a route elsewhere changes no quest")
end

function tests.aQuestsStep_fromTheQuestieExtensionFirst()
    local w = Load({ questie = function(id) return { name = "questie " .. id, mapID = 2, x = 0.1, y = 0.1 } end })
    local dest = w.GPS.QuestStep(9)
    H.assertEq(dest.name, "questie 9", "Questie's spots where it is installed")
    H.assertEq(dest.questID, 9, "marked with its quest")
    H.assertEq(Load({}).GPS.QuestStep(9).name, "game 9", "else the game's")
end

function tests.theKey_givesDirectionsToTheFocusedQuest()
    local w = Load({ watched = { 5 } })
    w.env.EasyFindGPS_FocusedQuest()
    H.assertEq(w.navigated[1].dest.questID, 5)
    local none = Load({})
    none.env.EasyFindGPS_FocusedQuest()
    H.assertEq(#none.navigated, 0)
    H.assertEq(none.errors[1], "GPS_NO_FOCUSED_QUEST", "says when there is none")
end

function tests.followingATrackedQuest_asTheSettingSays()
    -- Off until turned on (2026-12-11: "it absooutely shouldnt be on by default").
    local unset = Load({})
    H.assertEq(unset.GPS.FollowMode(), "off")
    H.assertFalse(unset.GPS.FollowPicked(5, nil), "by default a tracked quest starts nothing")
    H.assertEq(#unset.navigated, 0)
    local idle = Load({ db = IDLE })
    H.assertTrue(idle.GPS.FollowPicked(5, nil), "When no route is running: with none up")
    -- Tracking a quest opened the map (2026-12-11: "so unnecessary. questie doesn't do it").
    H.assertEq(idle.navigated[1].opts.quiet, true, "nothing opens: no map, no window")
    local busy = { dest = { questID = 3 } }
    H.assertFalse(Load({ db = IDLE }).GPS.FollowPicked(5, busy), "a route running stays")
    local always = Load({ db = ALWAYS, superTracked = 5 })
    H.assertTrue(always.GPS.FollowPicked(5, busy), "Always: the picked quest's route instead")
    H.assertEq(always.navigated[1].dest.leader, "quest", "one nobody asked for: TomTom's waypoint may take over")
    H.assertFalse(Load({ db = ALWAYS, superTracked = 3 }).GPS.FollowPicked(3, busy), "not again for the quest already routed")
    H.assertFalse(Load({ db = ALWAYS, superTracked = 5 }).GPS.FollowPicked(6, nil),
        "Always: a quest added to the tracker beside the followed one starts none")
    H.assertFalse(Load({ db = { gpsFollowQuest = "off" } }).GPS.FollowPicked(5, nil), "Off: never")
end

function tests.aQuestsRoute_goesOnWhenAnObjectiveIsDone()
    local route = { dest = { questID = 5 } }
    local w = Load({ route = route, objectives = { { finished = false, numFulfilled = 2 } } })
    w.onEvent()
    RunLater(w)
    H.assertEq(#w.navigated, 0, "the first look only notes where the quest stands")
    w.onEvent()
    RunLater(w)
    H.assertEq(#w.navigated, 0, "nothing changed, nothing planned (moving changes no objective)")
    w.objectives[1].numFulfilled = 3
    w.onEvent()
    RunLater(w)
    H.assertEq(#w.navigated, 0, "a count going up moves no step")
    w.objectives[1].finished, w.objectives[1].numFulfilled = true, 8
    w.onEvent()
    RunLater(w)
    H.assertEq(#w.navigated, 1, "an objective done: on to the next step")
    H.assertEq(w.navigated[1].dest.questID, 5)
    H.assertEq(w.navigated[1].opts.quiet, true, "without opening the map mid-fight")
end

function tests.goingOn_offWithItsSwitch()
    local route = { dest = { questID = 5 } }
    local w = Load({ route = route, db = { gpsQuestNext = false }, objectives = { { finished = false, numFulfilled = 0 } } })
    w.onEvent()
    RunLater(w)
    w.objectives[1].finished = true
    w.onEvent()
    RunLater(w)
    H.assertEq(#w.navigated, 0)
end

-- ==== Always ================================================================

function tests.always_startsDirectionsToTheQuestFollowed_once()
    local w = Load({ db = ALWAYS, watched = { 5 } })
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 1)
    H.assertEq(w.navigated[1].dest.questID, 5)
    H.assertEq(w.navigated[1].opts.quiet, true, "no window opened, no map page switched")
    H.assertEq(w.navigated[1].dest.leader, "quest")
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 1, "put away by the player, it stays away")
end

-- Turned to Always in the settings, the follower looks at once.
function tests.theSetting_isOffUntilSet_andStartsTheFollower()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find('}, "off",\n            function() return GPS.FollowMode and GPS.FollowMode() or "off" end,', 1, true) ~= nil,
        "the row's default is Off")
    H.assertTrue(src:find('if d then d.gpsFollowQuest = (v ~= "off") and v or nil end', 1, true) ~= nil,
        "Off is the unset value")
    H.assertTrue(src:find("if GPS.Follow and GPS.Follow.Later then GPS.Follow.Later() end", 1, true) ~= nil,
        "a change of the setting runs the follower")
end

-- The file returns early where its search rows are not wanted (the Questie
-- extension lists the log's quests): following placed after that return
-- never loaded with that extension installed, the setting, the key and the
-- next step with it (2026-12-11, /efd follow: "not loaded").
function tests.following_loadsBeforeAnyEarlyReturn()
    local src = Source()
    local from = assert(src:find("-- ==== following quests", 1, true))
    local to = assert(src:find("\n-- ====", from + 1, true), "a section after it")
    local n = 0
    for at, line in src:gmatch("()([^\n]*)") do
        n = n + 1
        if n > 6 and line:find("^if .* then return end%s*$") then
            H.assertTrue(at > to, "QuestDirections.lua line " .. n .. " returns before the following section ends: " .. line)
        end
    end
end

function tests.always_isNotTheDefault_norOff()
    local unset = Load({ watched = { 5 } })
    unset.GPS.Follow.Sync()
    H.assertEq(#unset.navigated, 0, "by default nothing starts on its own")
    local idle = Load({ db = IDLE, watched = { 5 } })
    idle.GPS.Follow.Sync()
    H.assertEq(#idle.navigated, 0, "nor with When no route is running")
    local off = Load({ db = { gpsFollowQuest = "off" }, watched = { 5 } })
    off.GPS.Follow.Sync()
    H.assertEq(#off.navigated, 0)
end

function tests.always_goesOnToTheNextQuest_afterATurnIn()
    local w = Load({ db = ALWAYS, watched = { 5 } })
    w.GPS.Follow.Sync()
    w.state.gone, w.state.watched = { [5] = true }, { 6 }
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 2)
    H.assertEq(w.navigated[2].dest.questID, 6)
    w.state.gone[6], w.state.watched = true, {}
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 2, "no quest left to follow")
end

function tests.always_aRouteAskedElsewhere_runsToItsEndFirst()
    local w = Load({ db = ALWAYS, watched = { 5 }, route = { dest = { name = "an inn" } } })
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 0, "the player's own route stays")
    w.route.arrived = true
    w.on.arrived()
    RunLater(w)
    H.assertEq(#w.navigated, 1, "arrived there: back to the quest")
    H.assertEq(w.navigated[1].dest.questID, 5)
end

-- A guide's route ends at a quest of its own (one to accept there): it is
-- a route asked elsewhere. Following's own, kept over a reload, gives way.
function tests.always_anothersRouteEndingAtAQuest_runsToItsEndFirst()
    local w = Load({ db = ALWAYS, watched = { 5 } })
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 1)
    w.state.gone = { [9] = true }
    w.on.routeStarted({ name = "a guide's stop", questID = 9 })
    w.route = { dest = { name = "a guide's stop", questID = 9 } }
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 1, "the guide's route stays, a quest at its end or not")
    local kept = Load({ db = ALWAYS, watched = { 3 }, route = { dest = { questID = 3, leader = "quest" } } })
    kept.state.superTracked = 5
    kept.GPS.Follow.Sync()
    H.assertEq(#kept.navigated, 1, "following's own route to another quest gives way")
    H.assertEq(kept.navigated[1].dest.questID, 5)
end

function tests.always_afterAnotherRoute_startsOver()
    local w = Load({ db = ALWAYS, watched = { 5 } })
    w.GPS.Follow.Sync()
    w.on.routeStarted({ name = "an inn" })
    w.route = { dest = { name = "an inn" } }
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 1)
    w.route = nil
    w.on.routeCleared()
    RunLater(w)
    H.assertEq(#w.navigated, 2, "that route put away: the quest's again")
end

function tests.always_theLastQuestsRoute_givesWayToThePick()
    local w = Load({ db = ALWAYS, watched = { 3 }, route = { dest = { questID = 3 } } })
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 0, "a route to the quest followed is running")
    w.state.superTracked = 5
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 1)
    H.assertEq(w.navigated[1].dest.questID, 5)
end

function tests.always_itsStepChangedWithNoRouteUp_startsTheNext()
    local w = Load({ db = ALWAYS, watched = { 5 }, objectives = { { finished = false } } })
    w.GPS.Follow.Sync()
    w.objectives[1].finished = true
    w.onEvent()
    RunLater(w)
    H.assertEq(#w.navigated, 2, "the route was put away on arrival; the next step still comes")
    local held = Load({ db = { gpsFollowQuest = "always", gpsQuestNext = false }, watched = { 5 }, objectives = { { finished = false } } })
    held.GPS.Follow.Sync()
    held.objectives[1].finished = true
    held.GPS.Follow.Sync()
    H.assertEq(#held.navigated, 1, "going on switched off: the quest only")
end

function tests.always_waitsForQuestiesSpots_andForAPlanInFlight()
    local w = Load({ db = ALWAYS, watched = { 5 }, loading = true })
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 0, "Questie's spots are not up")
    w.state.loading = false
    w.actions.followQuest()
    RunLater(w)
    H.assertEq(#w.navigated, 1, "its extension says when")
    local busy = Load({ db = ALWAYS, watched = { 5 }, planning = true })
    busy.GPS.Follow.Sync()
    H.assertEq(#busy.navigated, 0)
    busy.state.planning = false
    RunLater(busy)
    H.assertEq(#busy.navigated, 1, "looked at again once the plan is done")
end

function tests.always_aQuestWithNoPlaceYet_isLookedAtAgain()
    local w = Load({ db = ALWAYS, watched = { 5 }, noPlace = { [5] = true } })
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 0)
    w.state.noPlace = nil
    w.GPS.Follow.Sync()
    H.assertEq(#w.navigated, 1)
end

function tests.always_isToldOfTheLogTheTrackerAndTheWorld()
    local w = Load({})
    for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "SUPER_TRACKING_CHANGED", "QUEST_ACCEPTED",
                             "QUEST_REMOVED", "PLAYER_ENTERING_WORLD" }) do
        H.assertTrue(w.events[event], event)
    end
    for _, name in ipairs({ "routeStarted", "arrived", "routeCleared" }) do
        H.assertEq(type(w.on[name]), "function", name)
    end
    H.assertEq(type(w.actions.followQuest), "function", "the Questie extension's word")
end

local pass, fail, failures = H.runSuite("GPSFollowQuest", tests)
return { pass = pass, fail = fail, failures = failures }
