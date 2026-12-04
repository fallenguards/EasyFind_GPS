-- Tests for a death on the way (GPS.lua): a ghost's plans start
-- at its corpse, where it rises; risen, the route carries on from there,
-- or starts over from where the player rose when that is off its way.
local H = require("Harness")

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from .. " not in GPS.lua")
    local e = assert(src:find(to, s, true), to .. " not found")
    return src:sub(s, e - 1)
end

-- The ghost stands on zone map 10 (in continent 1); its corpse shows on
-- the continent map only.
local function Load()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    local chunk = Cut(src, "-- A ghost's corpse as a world point", "-- The start as a world point")
        .. Cut(src, "-- The steps changed under the route", "-- The route moves on to step target")
    local state = { ghost = false, px = 0.5, py = 0.5, corpse = { 0.3, 0.4 }, char = {}, plans = 0 }
    -- The planner: busy while state.planning; a plan asked keeps its answer's handler.
    local GPS = {
        IsPlanning = function() return state.planning end,
        Plan = function(_, _, _, done) state.plans, state.done = state.plans + 1, done end,
    }
    local env = setmetatable({
        GPS = GPS, L = { GPS_STEP_CORPSE = "Return to your corpse", GPS_STEP_SPIRIT_HEALER_FMT = "Talk to %s to come back to life" },
        -- The catalog's Spirit Healer nearest the ghost, as SpotOfID gives it (on map 10).
        ns = { Npcs = { SpotOfID = function(id) state.askedID = id return state.healer end } },
        UnitIsGhost = function() return state.ghost end,
        CharDB = function() return state.char end,
        WorldPos = function(_, x, y) return 1, x * 1000, y * 1000 end,
        PlayerWorldPos = function() return 1, state.px * 1000, state.py * 1000 end,
        C_Map = {
            GetBestMapForUnit = function() return 10 end,
            GetPlayerMapPosition = function() return { GetXY = function() return state.px, state.py end } end,
            GetMapInfo = function(m) return { parentMapID = m == 10 and 1 or nil } end,
        },
        C_DeathInfo = {
            GetCorpseMapPosition = function(m)
                if m ~= 1 or not state.corpse then return nil end
                return { GetXY = function() return state.corpse[1], state.corpse[2] end }
            end,
        },
        Route = function() return state.route end,
        TrackStep = function(i) state.route.active = i end,
        Arrive = function() state.arrived = true end,
        OffRoute = function() return state.off end,
        Reroute = function() state.rerouted = (state.rerouted or 0) + 1 end,
    }, { __index = _G })
    local LeadToCorpse, Risen = assert(load(chunk .. "\nreturn LeadToCorpse, Risen", "=GPS.lua corpse", "t", env))()
    return GPS, LeadToCorpse, Risen, state
end

local function Walk(text) return { kind = "travel", text = text, arrive = { ci = 1, wx = 0, wy = 0 } } end

local tests = {}

function tests.playerStart_aGhostStartsAtItsCorpse()
    local GPS, _, _, state = Load()
    local p = GPS.PlayerStart()
    H.assertEq(p.wx, 500, "alive: where the player stands")
    state.ghost = true
    p = GPS.PlayerStart()
    H.assertEq(p.m, 1, "the corpse found on the map above the ghost's")
    H.assertEq(p.wx, 300)
    H.assertEq(p.wy, 400)
    state.corpse = nil
    H.assertEq(GPS.PlayerStart().wx, 500, "no corpse to be found: where the ghost stands")
end

function tests.ghost_isLedToItsCorpseBeforeTheStepItWasOn()
    local _, LeadToCorpse, _, state = Load()
    state.route = { steps = { Walk("a"), Walk("b") }, active = 2 }
    state.ghost = true
    LeadToCorpse()
    H.assertEq(#state.route.steps, 3)
    H.assertTrue(state.route.steps[2].corpse, "the corpse step in front of the one it was on")
    H.assertEq(state.route.active, 2)
    H.assertEq(state.route.steps[2].from.wx, 500, "from where the ghost stands")
    LeadToCorpse()
    H.assertEq(#state.route.steps, 3, "led there once")
end

function tests.risen_onTheWayTheRouteCarriesOn()
    local _, LeadToCorpse, Risen, state = Load()
    state.route = { steps = { Walk("a"), Walk("b") }, active = 2 }
    state.ghost = true
    LeadToCorpse()
    state.ghost = false
    Risen()
    H.assertEq(#state.route.steps, 2, "the corpse step goes")
    H.assertEq(state.route.steps[2].text, "b")
    H.assertEq(state.route.active, 2)
    H.assertNil(state.rerouted, "nothing planned again")
end

function tests.risen_awayFromTheWayItStartsOverFromThere()
    local _, LeadToCorpse, Risen, state = Load()
    state.route = { steps = { Walk("a"), Walk("b") }, active = 1 }
    state.ghost = true
    LeadToCorpse()
    state.ghost, state.off = false, true
    Risen()
    H.assertEq(state.rerouted, 1, "the route again from where the player rose")
end

function tests.risen_withNothingLeftArrives()
    local _, _, Risen, state = Load()
    state.route = { steps = { { kind = "travel", corpse = true } }, active = 1 }
    Risen()
    H.assertTrue(state.arrived)
    H.assertNil(state.rerouted)
end

-- A guide's death skip (the deathSkip action): the ghost is led to the
-- Spirit Healer beside it, named on the step (its Target button reads it),
-- not back to its corpse; one too far off, the corpse after all.
function tests.deathSkip_theSpiritHealer_notTheCorpse()
    local GPS, LeadToCorpse, _, state = Load()
    state.route = { steps = { Walk("a"), Walk("b") }, active = 2 }
    state.ghost = true
    state.healer = { name = "Spirit Healer", mapID = 10, x = 0.52, y = 0.5 }
    GPS.deathSkip = true
    LeadToCorpse()
    local step = state.route.steps[2]
    H.assertTrue(step.corpse and step.spirit, "a ghost's step, to the healer")
    H.assertEq(state.askedID, 6491, "the graveyards' Spirit Healer")
    H.assertEq(step.text, "Talk to Spirit Healer to come back to life")
    H.assertEq(step.npc, "Spirit Healer", "for the Target button")
    H.assertEq(step.arrive.wx, 520, "at the healer, 20 yards off")
end

function tests.deathSkip_aHealerTooFar_theCorpse()
    local GPS, LeadToCorpse, _, state = Load()
    state.route = { steps = { Walk("a"), Walk("b") }, active = 2 }
    state.ghost = true
    state.healer = { name = "Spirit Healer", mapID = 10, x = 0.9, y = 0.5 }   -- 400 yards off
    GPS.deathSkip = true
    LeadToCorpse()
    H.assertNil(state.route.steps[2].spirit, "too far: not this ghost's graveyard")
    H.assertEq(state.route.steps[2].text, "Return to your corpse")
end

-- Zephras Isle's Spirit Healers are in no catalog: its ghosts were led
-- back to their corpses on a guide's death skip (2026-11-21). The guide's
-- step says where its healer stands; that spot is taken, however far.
function tests.deathSkip_theGuidesOwnSpot_whereTheCatalogHasNoneNear()
    local GPS, LeadToCorpse, _, state = Load()
    state.route = { steps = { Walk("a"), Walk("b") }, active = 2 }
    state.ghost = true
    state.healer = nil
    GPS.SetDeathSkip({ mapID = 10, x = 0.9, y = 0.5, name = "Spirit Healer" })
    local step = state.route.steps[2]
    H.assertTrue(step.corpse and step.spirit, "to the healer the guide names, 400 yards off")
    H.assertEq(step.arrive.wx, 900)
    H.assertEq(step.npc, "Spirit Healer", "named by the guide where the catalog has none")
    GPS.SetDeathSkip({ mapID = 10, x = 0.9, y = 0.5, name = "Spirit Healer" })
    H.assertEq(#state.route.steps, 3, "the same spot again: nothing")
    GPS.SetDeathSkip({ mapID = 10, x = 0.7, y = 0.5, name = "Spirit Healer" })
    H.assertEq(#state.route.steps, 3, "another spot: swapped, not added")
    H.assertEq(state.route.steps[2].arrive.wx, 700)
    GPS.SetDeathSkip(true)
    H.assertNil(state.route.steps[2].spirit, "no spot and none in the catalog: the corpse")
    GPS.SetDeathSkip(false)
    state.healer = { name = "Geistheiler", mapID = 10, x = 0.52, y = 0.5 }
    GPS.SetDeathSkip({ mapID = 10, x = 0.9, y = 0.5, name = "Spirit Healer" })
    H.assertEq(state.route.steps[2].npc, "Geistheiler", "the catalog's name for it, in the client's language")
    H.assertEq(state.route.steps[2].arrive.wx, 900, "at the guide's spot still")
    LeadToCorpse()
    H.assertEq(#state.route.steps, 3)
end

-- The guide's step coming up or going while the ghost walks: the one way
-- is swapped for the other, once.
function tests.deathSkip_switchedWhileAGhost_swapsTheWay()
    local GPS, LeadToCorpse, _, state = Load()
    state.route = { steps = { Walk("a"), Walk("b") }, active = 2 }
    state.ghost = true
    state.healer = { name = "Spirit Healer", mapID = 10, x = 0.52, y = 0.5 }
    LeadToCorpse()
    H.assertNil(state.route.steps[2].spirit, "no death skip: the corpse")
    GPS.SetDeathSkip(true)
    H.assertEq(#state.route.steps, 3, "swapped, not added")
    H.assertTrue(state.route.steps[2].spirit, "now the healer")
    GPS.SetDeathSkip(true)
    H.assertEq(#state.route.steps, 3, "the same again: nothing")
    GPS.SetDeathSkip(false)
    H.assertEq(#state.route.steps, 3)
    H.assertNil(state.route.steps[2].spirit, "the corpse again")
end


-- A body on Undercity's lift (Forever, 2026-12-04: "my body died on the lift
-- and the gps is going completely haywire. it cant even return me to my
-- corpse"): the game placed the corpse on no map, so no corpse leg was made
-- and the ghost's route froze on the walk after the lift, drawn from the
-- graveyard through the sewers. The spot where the player died stands in.
function tests.aCorpseTheGamePlacesNowhere_isWhereThePlayerDied()
    local GPS, LeadToCorpse, _, state = Load()
    state.ghost, state.corpse = true, nil
    state.char.deathAt = { m = 10, x = 0.2, y = 0.25, ci = 1, wx = 200, wy = 250 }
    local p = GPS.PlayerStart()
    H.assertEq(p.wx, 200, "a ghost's plan starts where it died")
    H.assertEq(p.wy, 250)
    state.route = { active = 1, steps = { Walk("Walk to Alchemy Trainer") } }
    LeadToCorpse()
    local step = state.route.steps[1]
    H.assertTrue(step.corpse, "led back to the body first")
    H.assertEq(step.go.wx, 200, "where it died")
    state.char.deathAt = nil
    state.route = { active = 1, steps = { Walk("Walk on") } }
    LeadToCorpse()
    H.assertFalse(state.route.steps[1].corpse == true, "nothing known at all: no leg made up")
end

function tests.theDeathIsNoted_andForgottenOnceRisen()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find('loginFrame:RegisterEvent("PLAYER_DEAD")', 1, true) ~= nil, "heard")
    H.assertTrue(src:find('if event == "PLAYER_DEAD" then\n        GPS.NoteDeath(true)', 1, true) ~= nil, "kept as it happens")
    H.assertTrue(src:find('if not UnitIsDeadOrGhost("player") then GPS.NoteDeath(false) end', 1, true) ~= nil, "forgotten once risen")
    H.assertTrue(src:find("if cc then cc.deathAt = dead and GPS.PlayerHere() or nil end", 1, true) ~= nil,
        "per character, so a reload as a ghost keeps it")
end

-- A ghost the corpse leg could not be given goes on as the living do (the
-- route planned again when off it), never frozen on the step it was on.
function tests.aGhostWithNoCorpseLeg_isNotFrozen()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find("if ghost ~= (step.corpse == true) then GhostOrRisen() return end", 1, true) == nil, "the old early return")
    H.assertTrue(src:find("if not (ghost and now and not now.corpse) then return end", 1, true) ~= nil, "on as for the living")
end


-- The body at the foot of Undercity's south lift, the ghost at the graveyard
-- above (Forever, 2026-12-04, /efd gpscorpse: corpse at Undercity 65.7, 53.3,
-- the leg one walk from 1887, 237): on foot alone the way went round by the
-- sewers. The leg planned as any route rides the lift down; once risen,
-- every step of it goes.
local function LiftLeg()
    return {
        { kind = "travel", text = "Go to the elevator to Undercity", go = { ci = 1, wx = 1553, wy = 241 } },
        { kind = "elevator", text = "Take the elevator down", go = { ci = 1, wx = 1553, wy = 241 }, arrive = { ci = 1, wx = 1534, wy = 241 } },
        { kind = "travel", text = "Walk to Return to your corpse", go = { ci = 1, wx = 1537, wy = 243 } },
    }
end

function tests.aBodyAtALiftsFoot_isReachedByTheLift_andTheLegGoesOnceRisen()
    local GPS, LeadToCorpse, Risen, state = Load()
    state.ghost = true
    state.route = { active = 1, steps = { Walk("Walk to Alchemy Trainer (inside)") } }
    LeadToCorpse()
    local walk = state.route.steps[1]
    H.assertTrue(walk.corpse and GPS.LegToPlan(state.route) == walk, "a plain walk at once")
    H.assertEq(state.plans, 1, "its way asked of the planner at once")
    state.done(LiftLeg())
    local s = state.route.steps
    H.assertEq(#s, 4)
    H.assertEq(s[2].kind, "elevator", "the lift down")
    H.assertTrue(s[1].corpse and s[2].corpse and s[3].corpse, "every step of it the corpse's")
    H.assertEq(s[3].text, "Return to your corpse", "its last says where it goes")
    H.assertEq(s[4].text, "Walk to Alchemy Trainer (inside)", "the route after it as it was")
    state.route.active, state.ghost = 2, false
    Risen()
    H.assertEq(#state.route.steps, 1, "risen: the whole leg gone")
    H.assertEq(state.route.active, 1, "on the step after it")
    H.assertEq(state.route.steps[1].text, "Walk to Alchemy Trainer (inside)")
end

function tests.aPlannedWayWithNoLift_leavesThePlainWalk()
    local GPS, LeadToCorpse, _, state = Load()
    state.ghost = true
    state.route = { active = 1, steps = { Walk("Walk on") } }
    LeadToCorpse()
    local leg = LiftLeg()
    leg[2] = { kind = "travel", text = "Walk", go = { ci = 1, wx = 1534, wy = 241 } }
    H.assertFalse(GPS.TakeCorpseLeg(state.route, leg), "walks only: the plain walk is the same")
    H.assertEq(#state.route.steps, 2)
    GPS.PlanCorpseLeg(state.route)
    H.assertEq(state.plans, 1, "not planned again this load")
    leg = LiftLeg()
    leg[2].kind = "taxi"
    H.assertFalse(GPS.TakeCorpseLeg(state.route, leg), "a flight is no ghost's")
end

-- Relogged as a ghost (Forever, 2026-12-04): the corpse walk was kept from
-- the load before, made before its way was planned, and never planned; the
-- arrow led by the plain walk. Each load plans it once, when the planner
-- is free; a leg already planned in is not planned again.
function tests.aCorpseWalkKeptFromTheLoadBefore_isPlannedOnceThisLoad()
    local GPS, _, _, state = Load()
    state.ghost = true
    local kept = { kind = "travel", corpse = true, text = "Return to your corpse", go = { m = 1420, x = 0.62, y = 0.76, ci = 1, wx = 1537, wy = 243 } }
    state.route = { active = 3, steps = { Walk("Go to the elevator"), Walk("Take the elevator down"), kept, Walk("Walk to Alchemy Trainer (inside)") } }
    state.planning = true
    GPS.PlanCorpseLeg(state.route)
    H.assertEq(state.plans, 0, "the planner busy: asked later")
    state.planning = false
    GPS.PlanCorpseLeg(state.route)
    H.assertEq(state.plans, 1, "asked once the planner is free")
    GPS.PlanCorpseLeg(state.route)
    H.assertEq(state.plans, 1, "once a load")
    state.done(LiftLeg())
    H.assertEq(#state.route.steps, 6, "its lift planned in")
    H.assertEq(state.route.steps[4].kind, "elevator")
    H.assertEq(GPS.LegToPlan(state.route), nil, "a leg with its lift: nothing to plan")
end

function tests.aGhostOnTheLeg_movesThroughItsLift_withoutPlanningAgain()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find("if not (nxt and nxt.corpse) then return end\n        leg = true", 1, true) ~= nil, "a step of the leg before its last: on")
    H.assertTrue(src:find("elseif ghost then\n        GPS.PlanCorpseLeg(route)", 1, true) ~= nil, "a ghost's walk to its body planned from the ticker")
    for _, gate in ipairs({ "if not leg and (route.replan or GPS.replanAsked)", "if not leg and route.avoidKey ~= avoidKey",
                            "if not planned and not leg and not (UnitOnTaxi" }) do
        H.assertTrue(src:find(gate, 1, true) ~= nil, gate)
    end
    H.assertTrue(src:find("GPS:Plan(nil, function() return GPS:BuildRoute(dest, nil, avoid, true, nil, here, math.huge) end", 1, true) ~= nil,
        "planned from where the ghost stands, any drop")
end

local pass, fail, failures = H.runSuite("GPSCorpse", tests)
return { pass = pass, fail = fail, failures = failures }
