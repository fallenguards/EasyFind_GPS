-- Directions that follow quests: a key to the focused quest, the quest the
-- player tracks followed as the setting says, and a quest's route going on
-- to its next step as each objective is done (a player's ask in Discord,
-- 2026-12-10: "set a hotkey to automatically route to your focussed quest").
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("QuestDirections.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Load(opts)
    opts = opts or {}
    local src = Source()
    local at = assert(src:find("-- ==== following quests", 1, true))
    local chunk = src:sub(at)
    local w = { navigated = {}, errors = {}, later = {}, route = opts.route }
    local objectives = opts.objectives or {}
    local GPS = { CurrentRoute = function() return w.route end }
    local env = setmetatable({
        GPS = GPS,
        EasyFind = { db = opts.db or {}, API = {
            HasAction = function(id, name) return opts.questie and id == "questie" and name == "questDestination" end,
            CallAction = function(_, _, id) return opts.questie and opts.questie(id) end,
        } },
        QL = {
            IsOnQuest = function(id) return opts.onQuest == nil or opts.onQuest[id] == true end,
            GetNumQuestWatches = function() return #(opts.watched or {}) end,
            GetQuestIDForQuestWatchIndex = function(i) return (opts.watched or {})[i] end,
            IsComplete = function(id) return (opts.complete or {})[id] == true end,
            GetQuestObjectives = function() return objectives end,
        },
        C_SuperTrack = { GetSuperTrackedQuestID = function() return opts.superTracked or 0 end },
        Destination = function(id) return { name = "game " .. id, mapID = 1, x = 0.5, y = 0.5, questID = id } end,
        Navigate = function(dest, o) w.navigated[#w.navigated + 1] = { dest = dest, opts = o } end,
        L = setmetatable({}, { __index = function(_, k) return k end }),
        Utils = {
            SafeAfter = function(_, fn) w.later[#w.later + 1] = fn end,
            RegisterEventIfValid = function() return true end,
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

local tests = {}

function tests.focused_theTrackedQuestElseTheTrackersFirst()
    H.assertEq(Load({ superTracked = 77, watched = { 5 } }).GPS.FocusedQuest(), 77, "the quest with the arrow")
    H.assertEq(Load({ watched = { 5, 6 } }).GPS.FocusedQuest(), 5, "else the tracker's first")
    H.assertNil(Load({}).GPS.FocusedQuest(), "none tracked")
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
    local idle = Load({})
    H.assertTrue(idle.GPS.FollowPicked(5, nil), "by default, with no route running")
    H.assertEq(idle.navigated[1].opts.popout, false, "without opening the window")
    local busy = { dest = { questID = 3 } }
    H.assertFalse(Load({}).GPS.FollowPicked(5, busy), "a route running stays by default")
    local always = Load({ db = { gpsFollowQuest = "always" } })
    H.assertTrue(always.GPS.FollowPicked(5, busy), "Always: the new quest's route instead")
    H.assertFalse(always.GPS.FollowPicked(3, busy), "not again for the quest already routed")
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
    w.objectives[1].finished, w.objectives[1].numFulfilled = true, 8
    w.onEvent()
    RunLater(w)
    H.assertEq(#w.navigated, 1, "an objective done: on to the next step")
    H.assertEq(w.navigated[1].dest.questID, 5)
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

local pass, fail, failures = H.runSuite("GPSFollowQuest", tests)
return { pass = pass, fail = fail, failures = failures }
