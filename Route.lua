-- Route engine: cheapest path in seconds over walks, flights, crossings and teleports.
-- Walk edges are made on the fly; the data ships places, never pairs.

local EasyFind = EasyFind
local ns = EasyFind and EasyFind._ns
if not ns or select(2, ...).tooOld then return end

local Route = {}
ns.GPSRoute = Route

local msqrt, mmax, mhuge, mfloor = math.sqrt, math.max, math.huge, math.floor

-- Inside the planner's slices the solver gives the frame back where the
-- walking grid's searches do (Nav.lua); anywhere else it runs through.
local function Pause()
    local Nav = ns.GPSNav
    if Nav and Nav.Pause then Nav.Pause() end
end
local tinsert, tsort, tconcat = table.insert, table.sort, table.concat
local sformat = string.format

local MOUNT_UP = 2          -- seconds to get on a mount
local RUN = 7               -- the game's run, yards a second
local BOARD_TAXI = 4        -- seconds at the flight master
local ABILITY_WAIT_MAX = 600 -- a cooldown longer than this is not worth waiting for
local TELEPORT_FIND = 8     -- seconds to find a teleport on the bars and load in
local TELEPORT_GUESS = 20   -- a landing guessed at the zone's middle
local RUNE = 17031          -- Rune of Teleportation
local HOSTILE_SECONDS = 1800 -- the other faction's boat or zeppelin: a last resort, never banned
local AVOID_SECONDS = 3600  -- a way the player chose to avoid: taken only when nothing else gets there
-- Which avoid setting each way of travel answers to. A teleport is the
-- way; its switch is "hearth" or "teleports" (BuildGraph).
local AVOID_KIND = { taxi = "taxi", boat = "boat", ferry = "boat", zeppelin = "zeppelin", skyship = "zeppelin",
                     portal = "portal", tram = "portal", teleport = "teleport" }
Route.AVOID_KIND = AVOID_KIND
-- Avoided until the player turns it off: the hearthstone is never the
-- route's own way, a line under it offers it when faster (2026-12-05);
-- a dungeon's teleport likewise (2026-12-13).
local AVOID_ON = { hearth = true, dungeon = true }
Route.AVOID_ON = AVOID_ON
local DUNGEON_CD = 28800    -- a dungeon's teleport: its cooldown, 8 h
local WALK_DETOUR = 1.2     -- without the walking grid: ground yards per straight yard
local PICKUP_YARDS = 150    -- an undiscovered flight master this far off a ride is on the way
-- Learning stops taken without asking: together at most this share of the
-- trip's time and this many seconds, at most this many stops.
local AUTO_LEARN_SHARE, AUTO_LEARN_CAP, AUTO_LEARN_STOPS = 0.05, 90, 3
local SUGGEST_MIN_SECONDS = 60
local SUGGEST_CANDIDATES = 12

-- Enum.FlightPathFaction as the recorder stores it: 1 Horde, 2 Alliance.
local FACTION_OF = { ["1"] = "Horde", ["2"] = "Alliance", [1] = "Horde", [2] = "Alliance" }
local function FactionOK(f, faction)
    if not f or f == "Neutral" or f == "0" or f == 0 then return true end
    return (FACTION_OF[f] or f) == faction
end

-- World coordinates

local function WorldPos(m, x, y)
    if not (m and x and y and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, ci, pos = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(x, y))
    if ok and pos then
        local wx, wy = pos:GetXY()
        return ci, wx, wy
    end
    return nil
end
Route.WorldPos = WorldPos

-- A point table with world coordinates, filled from the client when the
-- data did not carry them.
local function Resolve(p)
    if not p then return nil end
    if p.wx and p.wy and p.ci then return p end
    local ci, wx, wy = WorldPos(p.m, p.x, p.y)
    if not ci then return nil end
    return { m = p.m, x = p.x, y = p.y, ci = ci, wx = wx, wy = wy }
end

local function Dist(a, b)
    local dx, dy = a.wx - b.wx, a.wy - b.wy
    return msqrt(dx * dx + dy * dy)
end

local function MapName(m)
    if not m then return "?" end
    local ok, info = pcall(C_Map.GetMapInfo, m)
    return (ok and info and info.name) or ("map " .. tostring(m))
end

-- The client's own name for an area id: localized, where the data only
-- carries English.
local function AreaName(area)
    if not (area and C_Map and C_Map.GetAreaInfo) then return nil end
    local ok, name = pcall(C_Map.GetAreaInfo, area)
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- Where a hearth bound in this town lands: the data's town spot whose
-- area the client names the way GetBindLocation does.
local bindCache = {}
local function BindPoint(data, bindName)
    if not (data and data.binds and bindName) then return nil end
    local hit = bindCache[bindName]
    if hit ~= nil then return hit or nil end
    for area, p in pairs(data.binds) do
        if AreaName(area) == bindName then
            bindCache[bindName] = p
            return p
        end
    end
    -- Bound at an inn in a town's district: the town's spot.
    for area, town in pairs(data.bindAreas or {}) do
        if AreaName(area) == bindName and data.binds[town] then
            bindCache[bindName] = data.binds[town]
            return data.binds[town]
        end
    end
    bindCache[bindName] = false
    return nil
end

-- The graph

-- Landmass of a point: walking never crosses between two.
-- A spot (a circle) wins over its zone.
local function Landmass(data, p)
    local lm = data.landmass
    if not (lm and p) then return nil end
    local spots = lm.spots
    for i = 1, spots and #spots or 0 do
        local sp = spots[i]
        if sp.ci == p.ci then
            local dx, dy = p.wx - sp.wx, p.wy - sp.wy
            if dx * dx + dy * dy <= sp.r * sp.r then return sp.name end
        end
    end
    return lm.zones and p.m and lm.zones[p.m] or nil
end

-- Buildings the walking grid has no way into (Buildings.lua): a point in
-- one's hall outline is inside it; walks never join inside to outside,
-- only its enter and leave crossings do. Outline: world x, y pairs.
local function InOutline(poly, x, y)
    local inside, n = false, #poly
    local jx, jy = poly[n - 1], poly[n]
    for i = 1, n, 2 do
        local ix, iy = poly[i], poly[i + 1]
        if (iy > y) ~= (jy > y) and x < (jx - ix) * (y - iy) / (jy - iy) + ix then inside = not inside end
        jx, jy = ix, iy
    end
    return inside
end

local function BuildingAt(data, p)
    for _, b in ipairs(data and data.buildings or {}) do
        if p and p.ci == b.ci and p.wx and InOutline(b.hall, p.wx, p.wy) then return b end
    end
    return nil
end

-- Whether (ci, x, y) is in the hall of the building with this area id.
function Route.InHall(area, ci, x, y)
    local data = ns.GPSData
    for _, b in ipairs(data and data.buildings or {}) do
        if b.area == area then return b.ci == ci and InOutline(b.hall, x, y) end
    end
    return false
end

-- A goal in a hall's outline this close to one of its crossings is the
-- hall's (a portal there); elsewhere in the outline it is the street above.
local GOAL_IN_HALL = 25

-- This character's class, faction and race.
local function Me()
    return UnitClass and select(2, UnitClass("player")), UnitFactionGroup and UnitFactionGroup("player"),
        UnitRace and select(2, UnitRace("player"))
end

-- A teleport, the hearthstone's kind aside, this class, faction and race could have.
local function Fits(a, class, faction, race)
    return not a.bind and a.to and (not a.class or a.class == class) and (not a.faction or a.faction == faction)
        and (not a.race or a.race == race)
end

-- Whether the data lists a teleport this character could have.
function Route.HasTeleports(data)
    local class, faction, race = Me()
    for _, a in ipairs(data and data.abilities or {}) do
        if Fits(a, class, faction, race) then return true end
    end
    return false
end

-- ctx: start, goal, faction, canFly, data, cooldown(ability) -> seconds left,
-- known and listed { nodeID = true } (nil: every node learned / exists),
-- avoid { taxi, boat, zeppelin, portal, hearth, teleports = true }
local function BuildGraph(ctx)
    local avoid = ctx.avoid or {}
    local function Avoided(kind)
        local k = AVOID_KIND[kind] or kind
        local on = avoid[k]
        if on == nil then on = AVOID_ON[k] end
        return on and AVOID_SECONDS or 0
    end
    local data = ctx.data
    local speeds = data.speeds or { run = 7, mount = 14, fly = 30, taxi = 32 }
    local travelSpeed = ctx.canFly and (ctx.flySpeed or speeds.fly) or (ctx.groundSpeed or speeds.mount or 14)
    local nodes = {}          -- array of { p = point, kind, ... }
    local byCi = {}           -- continent -> array of node indexes

    -- Which building's hall a node stands in: a crossing's spot or a
    -- teleport's landing by its outline, the start when the player is
    -- indoors there, the goal when it is one of the hall's crossings.
    local function Inside(p, kind)
        local b = BuildingAt(data, p)
        if not b then return nil end
        if kind == "edgeFrom" or kind == "edgeTo" or kind == "teleportTo" then return b.area end
        if kind == "start" then return ctx.startIndoors and b.area or nil end
        if kind ~= "goal" then return nil end
        for _, e in ipairs(data.edges or {}) do
            for _, q in ipairs({ e.from, e.to }) do
                if q and q.ci == p.ci and q.wx and (q.wx - p.wx) ^ 2 + (q.wy - p.wy) ^ 2 <= GOAL_IN_HALL * GOAL_IN_HALL
                    and InOutline(b.hall, q.wx, q.wy) then
                    return b.area
                end
            end
        end
        return nil
    end

    local function AddNode(p, kind, extra)
        local n = { p = p, kind = kind, land = Landmass(data, p), inside = Inside(p, kind) }
        if extra then for k, v in pairs(extra) do n[k] = v end end
        nodes[#nodes + 1] = n
        local list = byCi[p.ci]
        if not list then
            list = {}
            byCi[p.ci] = list
        end
        list[#list + 1] = #nodes
        return #nodes
    end

    local startIdx = AddNode(ctx.start, "start")
    local goalIdx = AddNode(ctx.goal, "goal")

    -- Flight nodes and legs. An unlearned master can start a flight, never end or relay one.
    local taxiIdx = {}
    for id, n in pairs(data.nodes or {}) do
        if n.wx and n.ci and FactionOK(n.faction, ctx.faction) and (not ctx.listed or ctx.listed[id]) then
            local known = not ctx.known or ctx.known[id] or false
            local name = ctx.nodeName and ctx.nodeName(id) or n.n
            taxiIdx[id] = AddNode({ m = n.m, x = n.x, y = n.y, ci = n.ci, wx = n.wx, wy = n.wy }, "taxi",
                { id = id, name = name, unknown = not known or nil })
        end
    end
    local legs = {}           -- node index -> { { to = idx, sec = s }, ... }
    local taxiByCi = data.taxiByCi or {}
    -- Hops this account has flown, each way, over the estimate.
    local measured = ctx.flown or (ns.GPSFlights and ns.GPSFlights.Seconds)
    Pause()
    for i = 1, #(data.legs or {}) do
        if i % 256 == 0 then Pause() end
        local a, b, yd, flown = data.legs[i][1], data.legs[i][2], data.legs[i][3], data.legs[i][4]
        local ia, ib = taxiIdx[a], taxiIdx[b]
        if ia and ib then
            -- Measured seconds when this leg was flown; else the continent's
            -- taxi speed; else the global one.
            local ci = nodes[ia].p.ci
            local sec = flown or ((yd or 0) / (taxiByCi[ci] or speeds.taxi or 32))
            local pen = Avoided("taxi")
            if not nodes[ib].unknown then
                legs[ia] = legs[ia] or {}
                tinsert(legs[ia], { to = ib, sec = measured and measured(a, b) or sec, pen = pen })
            end
            if not nodes[ia].unknown then
                legs[ib] = legs[ib] or {}
                tinsert(legs[ib], { to = ia, sec = measured and measured(b, a) or sec, pen = pen })
            end
        end
    end

    -- Transport edges. A boat's cost is the ride plus the average wait at
    -- the dock for the next one.
    local hops = {}           -- node index -> { { to = idx, sec, edge }, ... }
    for i = 1, #(data.edges or {}) do
        if i % 8 == 0 then Pause() end
        local e = data.edges[i]
        -- Anyone may ride the other side's transport past its guards: kept,
        -- priced so it is only taken when nothing else gets there.
        local hostile = not FactionOK(e.faction, ctx.faction)
        -- A race-locked route (the Skyborne skyships) is for that race only.
        if (not e.race or e.race == ctx.race) and ctx.meets(e.req) then
            local f, t = Resolve(e.from), Resolve(e.to)
            -- A scanned map marker exists only for a character who can use
            -- the transport (unlocked, right phase): ask the client.
            if f and t and e.poi and ctx.hasMarker and ctx.hasMarker(f.m, e.n) == false then
                f = nil
            end
            if f and t then
                local fi = AddNode(f, "edgeFrom", { edge = e })
                local ti = AddNode(t, "edgeTo", { edge = e })
                local sec = (e.sec or 10) + (e.wait or 0) + (hostile and HOSTILE_SECONDS or 0)
                local pen = Avoided(e.kind)
                -- A timed route waits as long as its next departure; an
                -- untimed one, half its loop.
                local timed = e.route and e.stop and ctx.waitAt and true or nil
                hops[fi] = hops[fi] or {}
                tinsert(hops[fi], { to = ti, sec = sec, pen = pen, edge = e, hostile = hostile or nil, timed = timed })
                if e.bidir then
                    hops[ti] = hops[ti] or {}
                    tinsert(hops[ti], { to = fi, sec = sec, pen = pen, edge = e, reverse = true, hostile = hostile or nil })
                end
            end
        end
    end

    -- Teleports: from the start only, waiting out a short cooldown if needed.
    local teleports = {}
    for i = 1, #(data.abilities or {}) do
        if i % 8 == 0 then Pause() end
        local a = data.abilities[i]
        local dest
        if a.bind then
            -- Hearth landing: learned from the last hearth, else the bound town's
            -- spot, else the data's point when the bind is its inn.
            if ctx.hearth and ctx.hearth.point then
                dest = Resolve(ctx.hearth.point)
            elseif BindPoint(data, ctx.bindName) then
                dest = Resolve(BindPoint(data, ctx.bindName))
            elseif a.to and ctx.bindName and a.bind == ctx.bindName then
                dest = Resolve(a.to)
            end
        else
            dest = a.to and Resolve(a.to)
        end
        if dest and (not a.class or a.class == ctx.class) and (not a.faction or a.faction == ctx.faction)
            and (not a.race or a.race == ctx.race) and ctx.meets(a.req) and ctx.owns(a) then
            local wait = ctx.cooldown and ctx.cooldown(a) or 0
            if wait <= ABILITY_WAIT_MAX then
                -- The cast as the client prices it for this character now,
                -- with whatever shortens it; the data's figure stands in.
                local cast = a.cast or 0
                if a.id and C_Spell and C_Spell.GetSpellInfo then
                    local ok, info = pcall(C_Spell.GetSpellInfo, a.id)
                    if ok and info and info.castTime and info.castTime > 0 then cast = info.castTime / 1000 end
                end
                local ti = AddNode(dest, "teleportTo", { ability = a })
                local pen = Avoided(a.bind and "hearth" or "teleports")
                -- A dungeon's teleport answers to both switches.
                if Route.IsDungeon(a) then pen = mmax(pen, Avoided("dungeon")) end
                tinsert(teleports, { to = ti, sec = wait + cast + TELEPORT_FIND + (a.guess and TELEPORT_GUESS or 0),
                                     pen = pen, ability = a })
            end
        end
    end

    local mountUp = (not ctx.canFly and travelSpeed <= RUN + 0.5) and 0 or MOUNT_UP
    return {
        nodes = nodes, byCi = byCi, start = startIdx, goal = goalIdx,
        legs = legs, hops = hops, teleports = teleports, taxiIdx = taxiIdx,
        travelSpeed = travelSpeed, mountUp = mountUp, waitAt = ctx.waitAt,
        detour = (not ctx.canFly and data.classic) and WALK_DETOUR or 1,
        nav = not ctx.canFly and ns.GPSNav and ns.GPSNav.Ensure(ctx.start.ci) or nil,
        fly = ctx.canFly or nil,
        ride = (not ctx.canFly and travelSpeed > RUN + 0.5) or nil,
        walkSec = {}, walkWind = {}, walkNear = {}, least = {}, travel = {}, rides = {},
        footless = {},
        data = data,
    }
end

-- Two points within a few yards are the same spot: free, no mounting.
local function TravelCost(g, d, detour)
    if d <= 5 then return 0 end
    return g.mountUp + d * (detour or g.detour) / g.travelSpeed
end

local WALK_KEY = 65536
-- A heap id from here up is a walk not bounded yet, its key added.
local UNBOUND = WALK_KEY * WALK_KEY

-- The least a walk not yet priced can take, in running yards: the
-- straight line, or on the walking grid the landmarks' bound on its cost,
-- brought down to time (a yard off the road costs more than it takes), so
-- the solve tries far fewer ways before one holds.
local function LeastYards(g, i, j)
    local key = i * WALK_KEY + j
    local yards = g.least[key]
    if yards then return yards end
    local a, b = g.nodes[i].p, g.nodes[j].p
    yards = Dist(a, b)
    local Nav = ns.GPSNav
    if g.nav and Nav.Bound then
        local lower = Nav.Bound(a.ci, a.wx, a.wy, b.wx, b.wy)
        if lower and Nav.CostOverTime then lower = lower / Nav.CostOverTime() end
        if lower and lower > yards then yards = lower end
    end
    g.least[key] = yards
    return yards
end

-- A binary heap of (cost, id), the least cost first.
local Heap = {}
Heap.__index = Heap
local function NewHeap() return setmetatable({ k = {}, v = {}, n = 0 }, Heap) end
function Heap:Push(cost, id)
    local n = self.n + 1
    self.n = n
    local k, v = self.k, self.v
    while n > 1 do
        local parent = mfloor(n / 2)
        if k[parent] <= cost then break end
        k[n], v[n] = k[parent], v[parent]
        n = parent
    end
    k[n], v[n] = cost, id
end
function Heap:Pop()
    local n = self.n
    if n == 0 then return nil end
    local k, v = self.k, self.v
    local topK, topV = k[1], v[1]
    local lastK, lastV = k[n], v[n]
    k[n], v[n] = nil, nil
    n = n - 1
    self.n = n
    local i = 1
    while true do
        local c = i * 2
        if c > n then break end
        if c < n and k[c + 1] < k[c] then c = c + 1 end
        if k[c] >= lastK then break end
        k[i], v[i] = k[c], v[c]
        i = c
    end
    if n > 0 then k[i], v[i] = lastK, lastV end
    return topV, topK
end

-- A crossing's spot (a boat's stop on the water, the far end of a pier, a
-- portal's landing) can sit just off the ground the walking grid joins up.
-- It is reached from the ground within this many yards of it, by a walk
-- this close (the trouble is the last few yards, not the way there).
local CROSSING = { taxi = true, edgeFrom = true, edgeTo = true, teleportTo = true }
local BOARD, BOARD_NEAR = { near = 40 }, 600
-- A spot with no way to it (a lift's foot on a floor of its own) is proven
-- so from its own side within this many times the straight line and yards
-- more: searched from the land, the walk flooded the whole land first
-- (Thunder Bluff's lift foot, 1,345 tiles of a plan's 1,437, 2026-12-08).
local BOARD_WIND, BOARD_SLACK = 3, 200
-- The goal reached only a long way round (a trainer just off a bank the
-- grid does not step down from) is walked to within this many yards, the
-- arrival's own reach (GPS.lua ARRIVE.spot), when that is far shorter.
-- Only then: a floor under an upstairs trainer is near too. A goal no walk
-- reaches is gone near only once no route reaches it (Build's second
-- try): Freewind Post's flight master is up a lift, not the ground below.
local GOAL_NEAR = 8
local goalOpts = { near = GOAL_NEAR }
-- Or when that saves more than any stairway costs: a stop just inside a
-- shut gate was reached round the wall's end (Silverpine 46.1, 85.7,
-- 2026-12-02: 2686 against 1456, under the half by little).
local GOAL_NEAR_SAVES = 300
-- A goal on ground the grid lost (Hgarth's ledge, its trail too steep for
-- the bake): the nearest ground reached within this, the rest straight.
local LOST_NEAR = 60
local lostOpts = { near = LOST_NEAR }
-- A zone's goal is its map's middle, which can be off the ground the walks
-- know (Winterspring's is): the nearest ground this many cells off stands
-- for it.
local ZONE_GROUND_CELLS = 64

-- A walk's seconds on the walking grid by the cost it is chosen by (the
-- chosen route's walks are timed by their real path afterwards), and its
-- wind (yards per straight yard); no way on foot costs forever. With room
-- (seconds the walk may take and still beat the best route in hand), the
-- search gives up past it: the walk stays unpriced, its least raised past
-- the room, and nil comes back.
local function PriceWalk(g, i, j, room)
    local key = i * WALK_KEY + j
    local sec = g.walkSec[key]
    if sec then return sec, g.walkWind[key], g.walkNear[key] end
    local a, b = g.nodes[i].p, g.nodes[j].p
    local straight = Dist(a, b)
    local wind
    local Nav = ns.GPSNav
    if straight <= 5 then
        sec = TravelCost(g, straight)
    elseif Nav and Nav.Ensure(a.ci) then
        -- Searched from the land toward the crossing, so a walk that finds no
        -- way floods the land's ground, never the sea around a dock. On foot
        -- either way costs the same.
        local ni, nj = g.nodes[i], g.nodes[j]
        local from, to = a, b
        -- A drop goes one way: searched backwards, the walk is still priced
        -- the way it is walked.
        local rev = CROSSING[ni.kind] and not CROSSING[nj.kind] or nil
        if rev then from, to = b, a end
        -- The room in running yards; the search gives up by cost, which a
        -- yard off the road raises, so its limit is that much wider.
        local yards = room and room < mhuge and (room - g.mountUp) * g.travelSpeed or nil
        local limit = yards and yards * (Nav.CostOverTime and Nav.CostOverTime() or 1) or nil
        local cost, beyond, time
        if not g.footless[key] then
            local board = (CROSSING[ni.kind] or CROSSING[nj.kind]) and straight <= BOARD_NEAR
            cost, beyond, time = Nav.Walk(a.ci, from.wx, from.wy, to.wx, to.wy,
                                          (limit or rev) and { limit = limit, reverse = rev } or nil)
            -- Past the room: from the crossing's side (to), a short search
            -- proves no way in, or finds the walk itself; else it stays past.
            if not cost and beyond and board then
                local cap = (straight * BOARD_WIND + BOARD_SLACK) * (Nav.CostOverTime and Nav.CostOverTime() or 1)
                local back, past, backTime = Nav.Walk(a.ci, to.wx, to.wy, from.wx, from.wy, { limit = cap, reverse = not rev })
                if back then
                    cost, beyond, time = back, nil, backTime
                elseif not past then
                    beyond = nil
                end
            end
            if not cost and not beyond and board then
                cost, beyond, time = Nav.Walk(a.ci, from.wx, from.wy, to.wx, to.wy,
                                              (limit or rev) and { near = BOARD.near, limit = limit, reverse = rev } or BOARD)
            end
            if j == g.goal and not cost and not beyond then g.footless[key] = true end
        end
        if j == g.goal and (cost and (cost > 2 * straight + 50 or cost > straight + GOAL_NEAR_SAVES)
                            or not cost and g.lost) then
            goalOpts.limit = limit
            local nc, nb, nt = Nav.Walk(a.ci, a.wx, a.wy, b.wx, b.wy, goalOpts)
            if nc and (not cost or (nc * 2 < cost and cost - nc > 100) or cost - nc > GOAL_NEAR_SAVES) then
                cost, beyond, time = nc, nb, nt
                g.walkNear[key] = GOAL_NEAR
            elseif not cost and nb then
                beyond = true
            end
            if not cost and not beyond and not g.zoneGoal then
                lostOpts.limit = limit
                local lc, lb, lt = Nav.Walk(a.ci, a.wx, a.wy, b.wx, b.wy, lostOpts)
                if lc then
                    cost, beyond, time = lc, lb, lt
                    g.walkNear[key] = LOST_NEAR
                elseif lb then
                    beyond = true
                end
            end
        end
        if cost then
            -- Chosen by its cost, timed by its time (yards walked, swimming slower).
            sec, wind = g.mountUp + time / g.travelSpeed, time / straight
        elseif beyond then
            local least = g.least[key]
            if not least or yards + 0.001 > least then g.least[key] = yards + 0.001 end
            return nil
        else
            sec = mhuge
        end
    else
        sec = TravelCost(g, straight)
    end
    g.walkSec[key], g.walkWind[key] = sec, wind
    return sec, wind, g.walkNear[key]
end

-- A leg on foot or mounted on the ground; a flown one goes straight.
local function Walked(step)
    return step.kind == "travel" and not step.fly
end

-- A walk step's way drawn and kept, when it has one: the arrow follows
-- it and the split by zone reads it; its time was priced with it.
local function DrawWalk(s, a)
    local b = s.go or s.arrive
    if Walked(s) and a and b and a.wx and b.wx and a.ci == b.ci and Dist(a, b) > 5 then
        Route.WalkPath(a.ci, a.wx, a.wy, b.wx, b.wy, nil, s.near, s.corpse)
    end
end

-- The chosen route's walks drawn: the first (the one set out on) and, for
-- a zone goal, the last (cut at the border on the split), or every one.
-- The rest are drawn once the route is on screen (GPS.lua).
local function DrawWalks(steps, start, all, zoneGoal)
    local first, last
    for i = 1, #steps do
        if steps[i].kind == "travel" then
            first, last = first or i, i
        end
    end
    for i = 1, #steps do
        if all or i == first or (zoneGoal and i == last) then
            DrawWalk(steps[i], steps[i].from or (i > 1 and steps[i - 1].arrive) or start)
        end
    end
end

-- The travel edge from node i to j, one table per pair for the graph's
-- life, its seconds those of this visit.
local function TravelEdge(g, i, j, sec, wind)
    local key = i * WALK_KEY + j
    local e = g.travel[key]
    if not e then
        e = { to = j, kind = "travel" }
        g.travel[key] = e
    end
    e.sec, e.wind = sec, wind
    return e
end

-- Node i's rides, made once per graph: its flight legs, its crossings
-- and, from the start, the teleports.
local function Rides(g, i)
    local out = g.rides[i]
    if out then return out end
    out = {}
    local legs = g.legs[i]
    for j = 1, legs and #legs or 0 do
        out[#out + 1] = { to = legs[j].to, sec = BOARD_TAXI + legs[j].sec, pen = legs[j].pen, kind = "taxi" }
    end
    local hops = g.hops[i]
    for j = 1, hops and #hops or 0 do
        local h = hops[j]
        out[#out + 1] = { to = h.to, sec = h.sec, pen = h.pen, kind = h.edge.kind, edge = h.edge,
                          reverse = h.reverse, hostile = h.hostile, hop = (h.timed and not h.reverse) and h or nil }
    end
    if i == g.start then
        for j = 1, #g.teleports do
            local tp = g.teleports[j]
            out[#out + 1] = { to = tp.to, sec = tp.sec, pen = tp.pen, kind = "teleport", ability = tp.ability }
        end
    end
    g.rides[i] = out
    return out
end

-- State s is node s reached any way but on foot, s + n node s reached on
-- foot: no walk follows a walk, so stops never chain across a mountain.
-- From a node reached any other way, travel to everything on the same
-- continent (and landmass, without the walking grid); a walk not yet
-- priced on the grid costs the least it can. A timed crossing's wait
-- hangs on when its dock is reached: its edge is made for the visit.
-- A walk's bound costs a search at each end, so it waits on the heap at
-- its straight line and is worked out only once that comes up.
local function Dijkstra(g)
    local n = #g.nodes
    local nodes, walkSec, walkWind, nav, least = g.nodes, g.walkSec, g.walkWind, g.nav, g.least
    local bound = nav and 1
    local dist, prev, prevEdge, done = {}, {}, {}, {}
    dist[g.start] = 0
    local heap = NewHeap()
    heap:Push(0, g.start)
    local reached, pops = nil, 0
    while true do
        pops = pops + 1
        if pops % 32 == 0 then Pause() end
        local best, bestD = heap:Pop()
        if not best then break end
        if best >= UNBOUND then
            local key = best - UNBOUND
            local i, idx = mfloor(key / WALK_KEY), key % WALK_KEY
            local to = idx + n
            if not done[to] then
                local sec = TravelCost(g, LeastYards(g, i, idx), bound)
                local nd = dist[i] + sec
                if nd < (dist[to] or mhuge) then
                    dist[to], prev[to] = nd, i
                    prevEdge[to] = TravelEdge(g, i, idx, sec)
                    heap:Push(nd, to)
                end
            end
        -- An entry outdone since it was pushed is passed over.
        elseif not done[best] and bestD <= dist[best] then
            local onFoot = best > n
            local i = onFoot and best - n or best
            if i == g.goal then
                reached = best
                break
            end
            done[best] = true
            if not onFoot then
                local node = nodes[i]
                local same, land = g.byCi[node.p.ci], node.land
                for j = 1, same and #same or 0 do
                    local idx = same[j]
                    if idx ~= i and (nav or nodes[idx].land == land) and nodes[idx].inside == node.inside then
                        local key = i * WALK_KEY + idx
                        local priced = walkSec[key]
                        local yards = not priced and (least[key] or (not nav and LeastYards(g, i, idx)))
                        local to = idx + n
                        if priced or yards then
                            local sec = priced or TravelCost(g, yards, bound)
                            local nd = bestD + sec
                            if nd < (dist[to] or mhuge) then
                                dist[to], prev[to] = nd, best
                                prevEdge[to] = TravelEdge(g, i, idx, sec, priced and walkWind[key] or nil)
                                heap:Push(nd, to)
                            end
                        else
                            local nd = bestD + TravelCost(g, Dist(node.p, nodes[idx].p), bound)
                            if nd < (dist[to] or mhuge) then heap:Push(nd, UNBOUND + key) end
                        end
                    end
                end
            end
            local rides = Rides(g, i)
            for j = 1, #rides do
                local e = rides[j]
                local h = e.hop
                if h then
                    local wait = g.waitAt(h.edge.route, h.edge.stop, bestD)
                    e = { to = e.to, sec = wait and (h.sec - (h.edge.wait or 0) + wait) or h.sec, pen = e.pen,
                          kind = e.kind, edge = e.edge, hostile = e.hostile, liveWait = wait }
                end
                local to = e.to
                local nd = bestD + e.sec + (e.pen or 0)
                if nd < (dist[to] or mhuge) then
                    dist[to], prev[to], prevEdge[to] = nd, best, e
                    heap:Push(nd, to)
                end
            end
        end
    end
    if not reached then return nil end
    local path = {}
    local s = reached
    while s and s ~= g.start do
        tinsert(path, 1, { node = s > n and s - n or s, edge = prevEdge[s] })
        s = prev[s]
    end
    return path, dist[reached]
end

local SOLVE_ROUNDS = 48
-- A walk is searched within this many times its least and seconds more;
-- past that its least rises and the path is found again. Searched without
-- bound, a walk no foot can take (up Thunder Bluff's mesa to its flight
-- master) flooded the whole land first, three times a plan (2026-12-08).
local DEEPEN, DEEPEN_SLACK = 3, 60

-- The shortest path with its walks priced on the walking grid: only walks a
-- best path takes are looked up, then the path is found again until it
-- holds. Once a path is priced through, its cost is the one to beat: a
-- later path's walk is searched only within the room that leaves it, and
-- the hunt ends when no path can come in under it. A path still holding
-- an unpriced walk is no path: it could be one no foot can take.
local function Solve(g)
    local U, bestPath = mhuge, nil
    for _ = 1, SOLVE_ROUNDS do
        local path, cost = Dijkstra(g)
        if not (path and g.nav) then return path, cost end
        if cost >= U - 1e-6 then return bestPath, U end
        local fresh, beyond = false, false
        for i = 1, #path do
            local from = i > 1 and path[i - 1].node or g.start
            local e = path[i].edge
            if e.kind == "travel" and not g.walkSec[from * WALK_KEY + path[i].node] then
                fresh = true
                local room = U - (cost - e.sec)
                local deep = e.sec * DEEPEN + DEEPEN_SLACK
                if deep < room then room = deep end
                if not PriceWalk(g, from, path[i].node, room) then beyond = true end
            end
        end
        if not fresh then return path, cost end
        if not beyond then
            local real = 0
            for i = 1, #path do
                local from = i > 1 and path[i - 1].node or g.start
                local e = path[i].edge
                real = real + (e.kind == "travel" and g.walkSec[from * WALK_KEY + path[i].node] or (e.sec + (e.pen or 0)))
            end
            if real < U then U, bestPath = real, path end
        end
    end
    return bestPath, bestPath and U or nil
end

-- Path cost in seconds (avoided ways' penalties in), each walk priced on
-- the walking grid where it has one.
local function PathSeconds(g, path)
    local total = 0
    for i = 1, #path do
        local e = path[i].edge
        if g.nav and e.kind == "travel" then
            e.sec, e.wind, e.near = PriceWalk(g, i > 1 and path[i - 1].node or g.start, path[i].node)
        end
        total = total + e.sec + (e.pen or 0)
    end
    return total
end

-- Steps

local KIND_KEY = {
    portal = "GPS_STEP_PORTAL_FMT", boat = "GPS_STEP_BOAT_FMT", zeppelin = "GPS_STEP_ZEPPELIN_FMT",
    tram = "GPS_STEP_TRAM_FMT", ferry = "GPS_STEP_BOAT_FMT", skyship = "GPS_STEP_SKYSHIP_FMT",
    seam = "GPS_STEP_TRAVEL_FMT", enter = "GPS_STEP_ENTER_FMT", leave = "GPS_STEP_LEAVE_FMT",
    elevator = "GPS_STEP_ELEVATOR_FMT",
}
-- An overland step says how it goes: flown, ridden or on foot, as its time was worked out.
local function GoKey(g)
    return g.fly and "GPS_STEP_FLY_TO_FMT" or g.ride and "GPS_STEP_RIDE_TO_FMT" or "GPS_STEP_WALK_TO_FMT"
end

-- What a crossing's step says while its spot is still a way off: which
-- dock, tower or portal to head for, named by where it goes.
local REACH_KEY = {
    boat = "GPS_REACH_BOAT_FMT", ferry = "GPS_REACH_BOAT_FMT", zeppelin = "GPS_REACH_ZEPPELIN_FMT",
    skyship = "GPS_REACH_SKYSHIP_FMT", tram = "GPS_REACH_TRAM_FMT", portal = "GPS_REACH_PORTAL_FMT",
    enter = "GPS_REACH_ENTER_FMT", leave = "GPS_REACH_LEAVE_FMT", elevator = "GPS_REACH_ELEVATOR_FMT",
}
-- And once aboard: stay on until it lands.
local ABOARD_KEY = {
    boat = "GPS_STEP_BOAT_ABOARD_FMT", ferry = "GPS_STEP_BOAT_ABOARD_FMT", zeppelin = "GPS_STEP_ZEPPELIN_ABOARD_FMT",
    skyship = "GPS_STEP_SKYSHIP_ABOARD_FMT", tram = "GPS_STEP_TRAM_ABOARD_FMT",
}

-- Where a crossing leads: the dock area's own name, else its label;
-- the far map's name when ridden backwards or with neither.
local function EdgeDestName(e, reverse)
    local p = reverse and e.from or e.to
    local named = p and AreaName(p.area)
    if named then return named end
    if not reverse and e.dest then return e.dest end
    if not reverse and e.n then
        local dest = e.n:match("^[Pp]ortal to (.+)$") or e.n:match("^[Bb]oat to (.+)$")
            or e.n:match("^[Zz]eppelin to (.+)$") or e.n:match("^[Tt]ram to (.+)$") or e.n:match("^[Ss]hip to (.+)$")
        if dest then return dest end
    end
    return MapName(p and p.m)
end

-- A lift's step by the heights of the spawns at its two doors (Floors):
-- down or up, else nil (the step names where it goes).
local function LiftKey(a, b)
    local F = ns.GPSFloors
    local wa = F and a and a.wx and F.Want(a.ci, a.wx, a.wy, true)
    local za = wa and wa.z
    local wb = za and b and b.wx and F.Want(b.ci, b.wx, b.wy, true)
    local zb = wb and wb.z
    if not zb or za == zb then return nil end
    return zb < za and "GPS_STEP_ELEVATOR_DOWN" or "GPS_STEP_ELEVATOR_UP"
end
Route._LiftKey = LiftKey   -- tests
-- And on its platform: ride it the same way.
local LIFT_RIDE = { GPS_STEP_ELEVATOR_DOWN = "GPS_STEP_ELEVATOR_RIDE_DOWN", GPS_STEP_ELEVATOR_UP = "GPS_STEP_ELEVATOR_RIDE_UP" }

-- Floor of a crossing's spot ("upper"/"lower"), recorded by hand:
-- the client zeroes the player's height.
local function FloorHint(_, p)
    local fl = p and p.fl
    if fl == "upper" or fl == "lower" then return fl end
    return nil
end

-- A destination's floor in a room above or below the ground outside (an
-- inn's upper floor, a basement), or inside a cave under its hill, from
-- its spawn's height (Floors).
local function GoalFloor(p)
    local F = ns.GPSFloors
    if not (p and p.wx) then return nil end
    -- From a known spawn's height only: the grid's own guess said "inside"
    -- on Booty Bay's open deck (2026-12-09).
    local level = F and F.Level and F.Level(p.ci, p.wx, p.wy)
    if level == "upper" or level == "lower" then return level end
    if level then return "inside" end
    return nil
end

local FLOOR_WORDS = { upper = "GPS_FLOOR_UPPER", lower = "GPS_FLOOR_LOWER", inside = "GPS_FLOOR_INSIDE" }

local function WithFloor(text, floor)
    if not FLOOR_WORDS[floor] then return text end
    return text .. " (" .. tostring(ns.L[FLOOR_WORDS[floor]]) .. ")"
end
Route.WithFloor = WithFloor

-- A zeppelin tower's docks lie this close together; nearer is one dock.
local TOWER_YARDS, SAME_DOCK = 75, 10
local MASTER_YARDS = 40
local DOCK_ARRIVE = 0.3   -- of the gap to the next dock: the walk there is done this close
local LIFT_ARRIVE = 10    -- yards from a lift's door: the walk there is done this close
local SIDE_KEYS = { "GPS_SIDE_N", "GPS_SIDE_NE", "GPS_SIDE_E", "GPS_SIDE_SE",
                    "GPS_SIDE_S", "GPS_SIDE_SW", "GPS_SIDE_W", "GPS_SIDE_NW" }
local atan2 = math.atan2 or math.atan

-- A zeppelin dock p on a tower with others (Tirisfal's: Orgrimmar and
-- Grom'gol 58 yd apart): the tower's other docks { { wx, wy }, ... }, the
-- side p is on (from the docks' middle) and the yards to the nearest
-- other; nil on a tower of one.
local function TowerDocks(data, p, kind)
    if not (p and p.wx) then return nil end
    local others, gap = {}, nil
    local sx, sy = p.wx, p.wy
    local function Add(q)
        if not (q and q.wx and q.ci == p.ci) then return end
        local d = ((q.wx - p.wx) ^ 2 + (q.wy - p.wy) ^ 2) ^ 0.5
        if d <= SAME_DOCK or d > TOWER_YARDS then return end
        for _, o in ipairs(others) do
            if (o[1] - q.wx) ^ 2 + (o[2] - q.wy) ^ 2 <= SAME_DOCK * SAME_DOCK then return end
        end
        others[#others + 1] = { q.wx, q.wy }
        sx, sy = sx + q.wx, sy + q.wy
        if not gap or d < gap then gap = d end
    end
    for _, e in ipairs(data and data.edges or {}) do
        if e.kind == kind then
            Add(e.from)
            if e.bidir then Add(e.to) end
        end
    end
    if not gap then return nil end
    local n = #others + 1
    -- World x runs north, y west: clockwise from north, east positive.
    local angle = atan2(-(p.wy - sy / n), p.wx - sx / n)
    return others, SIDE_KEYS[mfloor(angle / (math.pi / 4) + 0.5) % 8 + 1], gap
end
Route._TowerDocks = TowerDocks   -- tests

-- A map, or a map under it (a zone's part).
local function InZone(m, zone)
    for _ = 1, 4 do
        if not m then return false end
        if m == zone then return true end
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
        m = info and info.parentMapID
    end
    return false
end

-- Where a ride boarded beside a spot lands in a zone: a guide's "Take the
-- Zeppelin to Stranglethorn Vale" with its spot at the tower (2026-12-07:
-- off the wrong zeppelin at Undercity, the guide's tower sent him back to
-- Orgrimmar). The landing as a map spot, or nil when no ride from near the
-- spot goes there.
local RIDE_SPOT_YD = 80
function Route.RideLanding(data, spot, zone, faction)
    if not (data and spot and zone) then return nil end
    local ci, wx, wy = WorldPos(spot.mapID, spot.x, spot.y)
    if not ci then return nil end
    local best, bestD
    local function Try(e, from, to)
        from = Resolve(from)
        if not (from and to and from.ci == ci and FactionOK(e.faction, faction) and InZone(to.m, zone)) then return end
        local d = msqrt((from.wx - wx) ^ 2 + (from.wy - wy) ^ 2)
        if d <= RIDE_SPOT_YD and (not bestD or d < bestD) then best, bestD = to, d end
    end
    for _, e in ipairs(data.edges or {}) do
        Try(e, e.from, e.to)
        if e.bidir then Try(e, e.to, e.from) end
    end
    return best and { mapID = best.m, x = best.x, y = best.y } or nil
end

-- The step boarding a zeppelin at p: named by the master who stands at
-- its dock and the tower's side where the tower has other docks; the
-- yards to the nearest other dock, nil on a tower of one.
local function ZeppelinStep(data, p, dest)
    local L = ns.L
    local others, side, gap = TowerDocks(data, p, "zeppelin")
    local Npcs = ns.Npcs
    local master = p and p.wx and Npcs and Npcs.TitledNear
        and Npcs.TitledNear("Zeppelin Master", p.ci, p.wx, p.wy, MASTER_YARDS, others)
    local text = master and (L["GPS_STEP_ZEPPELIN_AT_FMT"]):format(dest, master)
        or (L["GPS_STEP_ZEPPELIN_FMT"]):format(dest)
    if side then text = text .. " (" .. tostring(L[side]) .. ")" end
    return text, gap
end
Route._ZeppelinStep = ZeppelinStep   -- tests

-- Requirement table: quest, anyQuest, notQuest, minLevel, maxLevel, covenant,
-- reputation { id, standing }, art { map, artID }. Unanswerable counts as met.
local function Meets(req)
    if not req then return true end
    if req.quest and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, req.quest)
        if ok and not done then return false end
    end
    if req.notQuest and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, req.notQuest)
        if ok and done then return false end
    end
    if req.anyQuest and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local any = false
        for i = 1, #req.anyQuest do
            local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, req.anyQuest[i])
            if ok and done then any = true break end
        end
        if not any then return false end
    end
    if (req.minLevel or req.maxLevel) and UnitLevel then
        local lvl = UnitLevel("player") or 0
        if req.minLevel and lvl < req.minLevel then return false end
        if req.maxLevel and lvl > req.maxLevel then return false end
    end
    if req.covenant and C_Covenants and C_Covenants.GetActiveCovenantID then
        local ok, id = pcall(C_Covenants.GetActiveCovenantID)
        if ok and id ~= req.covenant then return false end
    end
    if req.reputation then
        local ok, fd = pcall(ns.Caps.FactionByID, req.reputation[1])
        if ok and fd and (fd.reaction or 0) < (req.reputation[2] or 0) then return false end
    end
    if req.art and C_Map and C_Map.GetMapArtID then
        local ok, art = pcall(C_Map.GetMapArtID, req.art[1])
        if ok and art and art ~= req.art[2] then return false end
    end
    return true
end

-- Whether map m is goal, or lies under it (Crystalsong Forest under
-- Northrend).
local function WithinMap(m, goal)
    local depth = 0
    while m and depth < 8 do
        if m == goal then return true end
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
        m = info and info.parentMapID
        depth = depth + 1
    end
    return false
end

-- A zone goal is reached on entering it: from any stop inside it the goal
-- is no walk further, so the way in is chosen, not the way to its middle.
local function ZoneGoal(g, zoneMap)
    g.zoneGoal, g.zoneMap = true, zoneMap
    local goal = g.nodes[g.goal].p
    for i = 1, #g.nodes do
        local p = g.nodes[i].p
        if i ~= g.goal and p and p.ci == goal.ci and WithinMap(p.m, zoneMap) then
            g.walkSec[i * WALK_KEY + g.goal], g.walkWind[i * WALK_KEY + g.goal] = 0, nil
        end
    end
end

-- One step per path element; consecutive flight legs fold into one flight.
-- goalStep: the last step's own sentence when the destination brings one.
local function Steps(g, path, goalName, goalStep)
    local L = ns.L
    -- A seam (Khaz Algar's Coreway) joins continent ids with no loading screen:
    -- the travel to it, the crossing and the travel after fold into one step.
    local folded, carry, k = {}, 0, 1
    while k <= #path do
        local el = path[k]
        local nxt, after = path[k + 1], path[k + 2]
        if el.edge.kind == "travel" and nxt and nxt.edge.kind == "seam" and after and after.edge.kind == "travel" then
            carry = carry + el.edge.sec + nxt.edge.sec
            k = k + 2
        else
            if carry > 0 then
                local e2 = {}
                for kk, v in pairs(el.edge) do e2[kk] = v end
                e2.sec = e2.sec + carry
                el = { node = el.node, edge = e2 }
                carry = 0
            end
            folded[#folded + 1] = el
            k = k + 1
        end
    end
    path = folded
    local steps = {}
    local i = 1
    -- The way to a flight master, dock or portal is its own step, named by what
    -- is taken there. approach = that way's seconds while pending.
    local approach, approachWind
    local function leadsInto(el, nxt)
        if not nxt or el.edge.kind ~= "travel" then return false end
        local node = g.nodes[el.node]
        if node.kind == "taxi" then return nxt.edge.kind == "taxi" end
        return node.edge ~= nil and nxt.edge.edge == node.edge
    end
    -- inside: the building whose hall the step's spot is in (Buildings.lua);
    -- yards: reached this close (a dock beside others), else the usual.
    local function Approach(spot, text, inside, yards)
        if not (approach and spot) then return end
        tinsert(steps, { kind = "travel", approach = true, text = text,
                         mapID = spot.m, x = spot.x, y = spot.y, go = spot, arrive = spot, sec = approach,
                         wind = approachWind, fly = g.fly, inside = inside, arriveYards = yards })
        approach, approachWind = nil, nil
    end
    while i <= #path do
        local el = path[i]
        local e = el.edge
        local node = g.nodes[el.node]
        if e.kind == "travel" and e.sec == 0 and #steps > 0 and not (node.kind == "goal" and g.zoneGoal) then
            -- Already there: the previous step ends on this spot.
            i = i + 1
        elseif leadsInto(el, path[i + 1]) then
            if e.sec > 0 then approach, approachWind = e.sec, e.wind end
            i = i + 1
        elseif e.kind == "travel" then
            local name
            if node.kind == "taxi" then name = node.name
            elseif node.kind == "edgeFrom" then
                -- A haul to a portal in another zone names the zone; the
                -- portal step that follows says what to take there.
                local from = g.nodes[i > 1 and path[i - 1].node or g.start]
                if from and from.p and node.p and from.p.m ~= node.p.m then name = MapName(node.p.m)
                else name = AreaName(node.p.area) or node.edge.n end
            elseif node.kind == "goal" then name = goalName
            else name = MapName(node.p.m) end
            -- A zone goal is reached on entering it: after a step that already
            -- lands inside it, the route ends where that step lands.
            local from = node.kind == "goal" and g.zoneGoal and #steps > 0 and g.nodes[i > 1 and path[i - 1].node or g.start]
            if from and from.p and WithinMap(from.p.m, g.zoneMap) then
                tinsert(steps, { kind = "travel", text = (L["GPS_STEP_ARRIVE_IN_FMT"]):format(name or "?"),
                                 mapID = from.p.m, x = from.p.x, y = from.p.y, go = from.p, arrive = from.p, sec = 0 })
            else
                local floor = node.kind == "goal" and not g.zoneGoal and GoalFloor(node.p) or nil
                tinsert(steps, { kind = "travel",
                                 text = WithFloor((node.kind == "goal" and goalStep) or (L[GoKey(g)]):format(name or "?"), floor),
                                 mapID = node.p.m, x = node.p.x, y = node.p.y, go = node.p, arrive = node.p, sec = e.sec,
                                 wind = e.wind, near = e.near, fly = g.fly, inside = node.inside, floor = floor,
                                 goalName = node.kind == "goal" and name or nil })
            end
            i = i + 1
        elseif e.kind == "taxi" then
            local fromNode = g.nodes[i > 1 and path[i - 1].node or g.start]
            local j = i
            local sec = 0
            while j <= #path and path[j].edge.kind == "taxi" do
                sec = sec + path[j].edge.sec
                j = j + 1
            end
            local last = g.nodes[path[j - 1].node]
            local fromName = fromNode and fromNode.name or "?"
            -- A flight from a master this character has not met yet: the
            -- step says to learn it there first.
            local learn = fromNode and fromNode.unknown or nil
            local key = learn and "GPS_STEP_FLY_NEW_FMT" or "GPS_STEP_FLY_FMT"
            local reachText = (L["GPS_REACH_FLIGHT_FMT"]):format(fromName)
            Approach(fromNode and fromNode.p, reachText)
            tinsert(steps, { kind = "taxi", text = (L[key]):format(fromName, last.name or "?"),
                             mapID = fromNode and fromNode.p.m, x = fromNode and fromNode.p.x, y = fromNode and fromNode.p.y,
                             go = fromNode and fromNode.p, arrive = last.p, sec = sec, edgeSec = sec,
                             reach = fromNode and fromNode.name, learn = learn, nodeID = fromNode and fromNode.id, toID = last.id,
                             reachText = reachText })
            i = j
        elseif e.kind == "teleport" then
            tinsert(steps, { kind = "teleport", text = (L["GPS_STEP_USE_FMT"]):format(e.ability.n or "?"),
                             mapID = node.p.m, x = node.p.x, y = node.p.y, go = nil, arrive = node.p, sec = e.sec, edgeSec = e.sec,
                             spellID = e.ability.id, itemID = e.ability.item, toy = e.ability.toy and true or nil,
                             abilityName = e.ability.n, inside = node.inside })
            i = i + 1
        else
            local building = (e.kind == "enter" or e.kind == "leave") and e.edge.area or nil
            local key = e.kind == "seam" and GoKey(g) or (building and e.edge.textKey) or KIND_KEY[e.kind] or "GPS_STEP_PORTAL_FMT"
            local from = g.nodes[i > 1 and path[i - 1].node or g.start]
            local lift = e.kind == "elevator" and LiftKey(from.p, node.p)
            if lift then key = lift end
            local floor = FloorHint(g, from.p)
            local wait = e.liveWait or e.edge.wait
            local dest = building and (AreaName(building) or e.edge.n) or EdgeDestName(e.edge, e.reverse)
            local reachKey = REACH_KEY[e.kind]
            local reachText = reachKey and WithFloor((L[reachKey]):format(dest), floor) or nil
            local text = WithFloor((L[key]):format(dest), floor)
            -- On a tower of several docks the walk there ends nearer this
            -- one than any other, so the wrong one never reads as reached.
            local dockGap
            if e.kind == "zeppelin" and not floor and not e.reverse then text, dockGap = ZeppelinStep(g.data, from.p, dest) end
            -- A lift's door is reached at the door, not from the hall's ring round it.
            Approach(from.p, reachText or (L[GoKey(g)]):format(AreaName(from.p.area) or MapName(from.p.m)), from.inside,
                (dockGap and dockGap * DOCK_ARRIVE) or (e.kind == "elevator" and LIFT_ARRIVE) or nil)
            -- The other faction's transport: said so on the step.
            if e.hostile then text = text .. " (" .. (_G["HOSTILE"] or "Hostile") .. ")" end
            -- A mesa's lift is two cars side by side: the other car's doors, this way round.
            local twin = e.edge.twin
            if twin then twin = e.reverse and { go = twin.to, arrive = twin.from } or { go = twin.from, arrive = twin.to } end
            tinsert(steps, { kind = e.kind, text = text, hostile = e.hostile, twin = twin,
                             mapID = from.p.m, x = from.p.x, y = from.p.y, go = from.p, arrive = node.p,
                             sec = e.sec - (e.hostile and HOSTILE_SECONDS or 0),
                             edgeSec = e.sec - (wait or 0) - (e.hostile and HOSTILE_SECONDS or 0), wait = wait,
                             live = e.liveWait and true or nil,
                             route = not e.reverse and e.edge.route or nil, stop = not e.reverse and e.edge.stop or nil,
                             reach = e.edge.n, reachText = reachText,
                             aboardText = (lift and L[LIFT_RIDE[lift]])
                                 or (ABOARD_KEY[e.kind] and (L[ABOARD_KEY[e.kind]]):format(dest)) or nil,
                             floor = floor, area = building, inside = from.inside })
            i = i + 1
        end
    end
    return steps
end

-- Advice: flight paths worth learning

-- Unlearned flight masters a short detour off a ride the route makes,
-- in route order; never the one a flight already starts from.
local function Pickups(g, path, used)
    local out, seen = {}, {}
    for i = 1, #path do
        local el = path[i]
        -- A leg that costs nothing is never travelled (into a zone goal, the
        -- trip ends where it is entered): nothing lies on its way.
        if el.edge.kind == "travel" and el.edge.sec > 0 then
            local a = g.nodes[i > 1 and path[i - 1].node or g.start].p
            local b = g.nodes[el.node].p
            local ab = Dist(a, b)
            local same = g.byCi[a.ci]
            for j = 1, same and #same or 0 do
                local n = g.nodes[same[j]]
                if n.kind == "taxi" and n.unknown and not seen[n.id] and not used[n.id] and same[j] ~= el.node then
                    local extra = Dist(a, n.p) + Dist(n.p, b) - ab
                    if extra <= PICKUP_YARDS then
                        seen[n.id] = true
                        out[#out + 1] = { id = n.id, name = n.name, p = n.p, detour = TravelCost(g, extra) }
                    end
                end
            end
        end
    end
    return out
end

local function MostSavedFirst(a, b) return a.most > b.most end

-- The unlearned flight master that would shorten this trip most, among those
-- nearest the start and goal; nil unless it saves a minute and a sixth.
local function BestToLearn(ctx, g, total, usedAsOrigin)
    if not ctx.known then return nil end
    local cands = {}
    for id, idx in pairs(g.taxiIdx) do
        local n = g.nodes[idx]
        if n.unknown and not usedAsOrigin[id] then
            local d = mhuge
            if n.p.ci == ctx.goal.ci then d = Dist(n.p, ctx.goal) end
            if n.p.ci == ctx.start.ci then d = math.min(d, Dist(n.p, ctx.start)) end
            if d < mhuge then cands[#cands + 1] = { id = id, d = d, n = n } end
        end
    end
    tsort(cands, function(a, b) return a.d < b.d end)
    local known = {}
    for k, v in pairs(ctx.known) do known[k] = v end
    local trial = {}
    for k, v in pairs(ctx) do trial[k] = v end
    trial.known = known
    -- Each trip with unpriced walks first: the most it could save.
    local trips = {}
    for i = 1, mmax(0, math.min(#cands, SUGGEST_CANDIDATES)) do
        Pause()
        local c = cands[i]
        known[c.id] = true
        local g2 = BuildGraph(trial)
        if g.zoneGoal then ZoneGoal(g2, g.zoneMap) end
        local path2, t2 = Dijkstra(g2)
        known[c.id] = nil
        if path2 and total - t2 >= SUGGEST_MIN_SECONDS then
            trips[#trips + 1] = { c = c, g = g2, most = total - t2 }
        end
    end
    tsort(trips, MostSavedFirst)
    -- Then priced on the walking grid, until no trip left could beat the best found.
    local best
    for i = 1, #trips do
        local trip = trips[i]
        if best and trip.most <= best.save then break end
        local path2 = Solve(trip.g)
        local t2 = path2 and PathSeconds(trip.g, path2) or mhuge
        local save = total - t2
        if save >= SUGGEST_MIN_SECONDS and save >= total / 6 and (not best or save > best.save) then
            best = { id = trip.c.id, name = trip.c.n.name, p = trip.c.n.p, save = save, total = t2 }
            -- How that trip goes, its rides and flights: often not the way
            -- shown, so the tip lists them.
            local way = {}
            for _, s in ipairs(Steps(trip.g, path2)) do
                if s.kind ~= "travel" and s.text then way[#way + 1] = s.text end
            end
            best.way = way
        end
    end
    return best
end

-- What this character can use, from the client

local knownCache          -- { at = GetTime(), set, listed, names }
local markerCache = {}    -- mapID -> { at = GetTime(), names = { name = true } }
local CACHE_SECONDS = 120

-- Learned flight points, the points listed at all, and their client names.
-- Nil when the client cannot say: every point counts.
local function KnownFlightNodes(data)
    if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then return nil end
    local now = GetTime and GetTime() or 0
    if knownCache and now - knownCache.at < CACHE_SECONDS then return knownCache.set, knownCache.listed, knownCache.names end
    local maps, set, listed, names, seen = {}, {}, {}, {}, 0
    for _, n in pairs(data.nodes or {}) do
        if n.m then maps[n.m] = true end
    end
    for m in pairs(maps) do
        Pause()
        local ok, list = pcall(C_TaxiMap.GetTaxiNodesForMap, m)
        if ok and list then
            for i = 1, #list do
                local info = list[i]
                if info.nodeID then
                    seen = seen + 1
                    listed[info.nodeID] = true
                    if info.name and info.name ~= "" then names[info.nodeID] = info.name end
                    if not info.isUndiscovered then set[info.nodeID] = true end
                end
            end
        end
    end
    if seen == 0 then return nil end
    knownCache = { at = now, set = set, listed = listed, names = names }
    return set, listed, names
end

-- Whether the client shows this character the named marker on the map.
local function MarkerPresent(m, name)
    if not (C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap and m and name) then return nil end
    local now = GetTime and GetTime() or 0
    local c = markerCache[m]
    if not c or now - c.at >= CACHE_SECONDS then
        Pause()
        local names, count = {}, 0
        local ok, ids = pcall(C_AreaPoiInfo.GetAreaPOIForMap, m)
        if ok and ids then
            for i = 1, #ids do
                local ok2, info = pcall(C_AreaPoiInfo.GetAreaPOIInfo, m, ids[i])
                if ok2 and info and info.name then
                    names[info.name:lower()] = true
                    count = count + 1
                end
            end
        end
        c = { at = now, names = names, count = count }
        markerCache[m] = c
    end
    -- No markers listed is no verdict: far maps list theirs only sometimes.
    -- "Absent" needs other markers shown; names match loosely.
    if c.count == 0 then return nil end
    local lname = name:lower()
    if c.names[lname] then return true end
    for n in pairs(c.names) do
        if lname:find(n, 1, true) == 1 or n:find(lname, 1, true) == 1 then return true end
    end
    return false
end
-- For the dev tools' route study: the per-character gates, inspectable.
Route.MarkerPresent = MarkerPresent
Route.KnownFlightNodes = KnownFlightNodes

-- Flight masters seen as known at a flight master (filled from saved
-- variables): known whatever the map listing says.
Route.recordedKnown = nil
-- Riding as the client rules it: the riding skill each riding spell
-- gives, and per mount type what it can do, best first:
-- { riding skill, spell to know (0 none), ground %, flying % or "sky", steady style }.
-- gps_riding.py: begin
local RIDING = {
    forever = {
        skill = { [33388] = 75, [33391] = 150 },
        sets = {
            { { 75, 0, 60 } },
            { { 150, 0, 100 } },
            { { 75, 825, 60 } },
            { { 150, 825, 100 } },
            { { 75, 828, 60 } },
            { { 150, 828, 100 } },
            { { 75, 826, 60 } },
            { { 150, 826, 100 } },
            { { 75, 10861, 60 } },
            { { 150, 10861, 100 } },
            { { 75, 18995, 60 } },
            { { 150, 18995, 100 } },
            { { 75, 10907, 60 } },
            { { 150, 10907, 100 } },
            { { 75, 10906, 60 } },
            { { 150, 10906, 100 } },
            { { 75, 824, 60 } },
            { { 150, 824, 100 } },
            { { 0, 0, 60 } },
            { { 0, 0, 100 } },
            { { 150, 1285849, 100 } },
            { { 75, 1285849, 60 } },
            { { 150, 0, 100 }, { 75, 0, 60 } },
        },
        types = {
            [453] = 1, [454] = 2, [455] = 3, [456] = 4, [457] = 5, [458] = 6, [459] = 7, [460] = 8,
            [461] = 9, [462] = 10, [463] = 11, [464] = 12, [465] = 13, [466] = 14, [467] = 15, [468] = 16,
            [469] = 17, [470] = 18, [471] = 19, [472] = 20, [473] = 21, [474] = 22, [475] = 19, [476] = 2,
            [485] = 23, [487] = 20,
        },
    },
    retail = {
        skill = { [33388] = 75, [33391] = 150, [34090] = 225, [34091] = 300, [90265] = 375 },
        sets = {
            { { 150, 0, 100 }, { 75, 0, 60 } },
            { { 0, 0, 100, 320 } },
            { { 375, 0, 100, 420, true }, { 300, 0, 100, 320, true }, { 225, 0, 100, 220, true }, { 150, 0, 100 }, { 75, 0, 60 } },
            { { 0, 0, 60 } },
            { { 0, 0, 100 } },
            { { 75, 376777, 100, "sky" }, { 375, 0, 100, 420, true }, { 300, 0, 100, 320, true }, { 225, 0, 100, 220, true }, { 150, 0, 100 }, { 75, 0, 60 } },
            { { 375, 0, 100, 310, true }, { 300, 0, 100, 280, true }, { 225, 0, 100, 150, true }, { 150, 0, 100 }, { 75, 0, 60 } },
            { { 0, 0, 0, "sky" } },
            { { 1, 0, 100, "sky" }, { 150, 0, 100 }, { 75, 0, 60 } },
            { { 0, 0, 100, "sky" } },
            { { 0, 0, 100, "sky" }, { 75, 0, 60 } },
            { { 75, 376777, 100, "sky" }, { 0, 0, 0, "sky" } },
            { { 75, 376777, 100, "sky" }, { 375, 0, 100, 310, true }, { 300, 0, 100, 280, true }, { 225, 0, 100, 150, true }, { 150, 0, 100 }, { 75, 0, 60 } },
            { { 375, 0, 100, 420, true }, { 300, 0, 100, 320, true }, { 225, 0, 100, 220, true }, { 0, 0, 0, "sky" } },
        },
        types = {
            [230] = 1, [242] = 2, [247] = 3, [284] = 4, [291] = 5, [402] = 6, [407] = 7, [409] = 8,
            [411] = 9, [412] = 1, [424] = 6, [426] = 10, [430] = 11, [435] = 12, [436] = 13, [437] = 6,
            [442] = 14, [444] = 6, [445] = 6, [446] = 10, [447] = 5,
        },
    },
    mists = {
        skill = { [33388] = 75, [33391] = 150, [34090] = 225, [34091] = 300, [90265] = 375 },
        sets = {
            { { 150, 0, 100 } },
            { { 150, 0, 100 }, { 75, 0, 60 } },
            { { 150, 0, 100, nil, nil, 531 }, { 75, 0, 60, nil, nil, 531 } },
            { { 0, 0, 100, 280 } },
            { { 375, 115913, 100, 310, nil, 870 }, { 300, 115913, 100, 280, nil, 870 }, { 225, 115913, 100, 150, nil, 870 }, { 375, 90267, 100, 310, nil, 646 }, { 300, 90267, 100, 280, nil, 646 }, { 225, 90267, 100, 150, nil, 646 }, { 375, 90267, 100, 310, nil, 1 }, { 300, 90267, 100, 280, nil, 1 }, { 225, 90267, 100, 150, nil, 1 }, { 375, 90267, 100, 310, nil, 0 }, { 300, 90267, 100, 280, nil, 0 }, { 225, 90267, 100, 150, nil, 0 }, { 375, 54197, 100, 310, nil, 571 }, { 300, 54197, 100, 280, nil, 571 }, { 225, 54197, 100, 150, nil, 571 }, { 375, 0, 100, 310, nil, 530 }, { 300, 0, 100, 280, nil, 530 }, { 225, 0, 100, 150, nil, 530 }, { 150, 0, 100 }, { 75, 0, 60 } },
            { { 375, 130487, 100, 310, nil, 870 }, { 300, 130487, 100, 280, nil, 870 }, { 225, 130487, 100, 150, nil, 870 }, { 375, 130487, 100, 310, nil, 646 }, { 300, 130487, 100, 280, nil, 646 }, { 225, 130487, 100, 150, nil, 646 }, { 375, 130487, 100, 310, nil, 1 }, { 300, 130487, 100, 280, nil, 1 }, { 225, 130487, 100, 150, nil, 1 }, { 375, 130487, 100, 310, nil, 0 }, { 300, 130487, 100, 280, nil, 0 }, { 225, 130487, 100, 150, nil, 0 }, { 375, 130487, 100, 310, nil, 571 }, { 300, 130487, 100, 280, nil, 571 }, { 225, 130487, 100, 150, nil, 571 }, { 375, 130487, 100, 310, nil, 530 }, { 300, 130487, 100, 280, nil, 530 }, { 225, 130487, 100, 150, nil, 530 }, { 150, 130487, 100 }, { 75, 130487, 60 } },
            { { 150, 0, 150 } },
        },
        types = {
            [225] = 1, [230] = 2, [241] = 3, [242] = 4, [248] = 5, [263] = 6, [486] = 7,
        },
    },
}
-- gps_riding.py: end

local STEADY_STYLE = 404468   -- the "Flight Style: Steady" aura
-- The capability sets of the mounts this character owns; nil until the
-- journal is walked again (a mount learned or lost).
local ownedSets
-- Era and TBC keep mounts as items, no journal: the best in the bags (an
-- epic one the 100% kind) or a paladin's or warlock's own; false for none.
local bagMount
local CLASS_MOUNTS = { [13819] = 60, [23214] = 100, [5784] = 60, [23161] = 100 }

function Route.ForgetKnown() knownCache = nil end
function Route.ForgetMounts() ownedSets, bagMount = nil, nil end

if CreateFrame then
    local f = CreateFrame("Frame")
    f:RegisterEvent("TAXI_NODE_STATUS_CHANGED")
    f:SetScript("OnEvent", function() knownCache = nil end)
    local mounts = CreateFrame("Frame")
    for _, event in ipairs({ "NEW_MOUNT_ADDED", "COMPANION_LEARNED", "COMPANION_UNLEARNED", "BAG_UPDATE_DELAYED",
                             "LEARNED_SPELL_IN_TAB" }) do
        ns.Utils.RegisterEventIfValid(mounts, event)
    end
    mounts:SetScript("OnEvent", Route.ForgetMounts)
end

local function BagMountPct()
    if bagMount ~= nil then return bagMount or nil end
    bagMount = false
    local C = C_Container
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local quality = C_Item and C_Item.GetItemQualityByID
    if C and C.GetContainerNumSlots and C.GetContainerItemID and info then
        for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
            for slot = 1, C.GetContainerNumSlots(bag) or 0 do
                local id = C.GetContainerItemID(bag, slot)
                if id then
                    local _, _, _, _, _, classID, subclassID = info(id)
                    if classID == 15 and subclassID == 5 then
                        bagMount = mmax(bagMount or 0, (quality and quality(id)) == 4 and 100 or 60)
                    end
                end
            end
        end
    end
    for spell, pct in pairs(CLASS_MOUNTS) do
        if IsPlayerSpell and IsPlayerSpell(spell) then bagMount = mmax(bagMount or 0, pct) end
    end
    return bagMount or nil
end

local function OwnedSets(rules)
    if ownedSets then return ownedSets end
    -- Kept once whole: a paused plan's half list is no answer to another caller.
    local owned = {}
    local J = C_MountJournal
    local ids = J and J.GetMountIDs and J.GetMountIDs()
    for i = 1, ids and #ids or 0 do
        if i % 32 == 0 then Pause() end
        local _, _, _, _, _, _, _, _, _, hidden, collected = J.GetMountInfoByID(ids[i])
        if collected and not hidden then
            local set = rules.types[select(5, J.GetMountInfoExtraByID(ids[i]))]
            if set then owned[set] = true end
        end
    end
    ownedSets = owned
    return owned
end

-- The capability the game picks: the first whose needs are met, a map's
-- own only on that map (map: the world map the character is on).
local function Capability(set, riding, flyable, sky, steady, map)
    for i = 1, #set do
        local c = set[i]
        if riding >= c[1] and (c[2] == 0 or (IsPlayerSpell and IsPlayerSpell(c[2]))) and (not c[6] or c[6] == map) then
            local fly = c[4]
            if not fly or (fly == "sky" and sky and not steady) or (fly ~= "sky" and flyable and (steady or not c[5])) then
                return c[3], fly
            end
        end
    end
end

-- This character's pace on the ground and in the air, yards a second
-- (flying nil when it cannot fly), and whether the spot it stands on lets
-- it take off. Flying is what it can ride out in the world, not only here:
-- a no-fly city or a building must not ground a whole trip.
function Route.Riding(data)
    local caps = ns.Caps or {}
    local rules = caps.mists and RIDING.mists or RIDING[(data and data.classic) and "forever" or "retail"]
    local map = GetInstanceInfo and select(8, GetInstanceInfo())
    local riding = 0
    for spell, skill in pairs(rules.skill) do
        if skill > riding and IsPlayerSpell and IsPlayerSpell(spell) then riding = skill end
    end
    local okFly, here = pcall(IsFlyableArea)
    here = okFly and here and true or false
    -- Retail's open world takes skyriding everywhere; Mists flies by licence.
    local sky = not caps.mists
    local steady = false
    local aura = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and C_UnitAuras.GetPlayerAuraBySpellID(STEADY_STYLE)
    if not (issecretvalue and issecretvalue(aura)) then steady = aura ~= nil end
    local skySpeed = data and data.speeds and data.speeds.fly or 30
    local groundPct, fly = nil, nil
    for set in pairs(OwnedSets(rules)) do
        local pct = Capability(rules.sets[set], riding, false, false, false, map)
        if pct and (not groundPct or pct > groundPct) then groundPct = pct end
        local _, flies = Capability(rules.sets[set], riding, true, sky, steady, map)
        local speed = flies == "sky" and skySpeed or flies and RUN * (1 + flies / 100) or nil
        if speed and (not fly or speed > fly) then fly = speed end
    end
    -- An epic mount from the bags runs at 100% with Journeyman riding, on
    -- Era from level 60 (no riding spell to ask there).
    if not groundPct and (caps.era or caps.tbc) then
        groundPct = BagMountPct()
        local level = UnitLevel and UnitLevel("player") or 0
        if groundPct == 100 and not (riding >= 150 or (caps.era and level >= 60)) then groundPct = 60 end
    end
    -- Anniversary ships no mount tables: Expert riding flies at 150%,
    -- Artisan at 280%, in Outland alone.
    if caps.tbc and map == 530 and IsPlayerSpell then
        local pct = IsPlayerSpell(34091) and 280 or IsPlayerSpell(34090) and 150 or nil
        if pct then fly = RUN * (1 + pct / 100) end
    end
    return groundPct and RUN * (1 + groundPct / 100) or RUN, fly, here
end

function Route.GroundSpeed(data) return (Route.Riding(data)) end

-- A trip flies when the character can fly at all, except one inside the
-- no-fly map it starts on (a city's streets), which stays on foot.
function Route.TripFlies(fly, here, start, goal)
    return fly ~= nil and (here or start.m ~= goal.m)
end
-- For the dev tools' riding probe.
Route.RIDING, Route.RidingCapability = RIDING, Capability

-- Seconds for this many yards from a standstill, as the engine prices travel.
-- opts.taxi: on a flight. opts.wind: a walk's yards walked per straight yard.
function Route:TravelSeconds(yards, opts)
    local data = (opts and opts.data) or ns.GPSData
    local speeds = data and data.speeds or { run = 7, mount = 14, fly = 30, taxi = 32 }
    if not yards or yards <= 5 then return 0 end
    if opts and opts.taxi then return yards / (speeds.taxi or 32) end
    local canFly, flySpeed = opts and opts.canFly, opts and opts.flySpeed
    if canFly == nil then
        local _, fly = Route.Riding(data)
        canFly, flySpeed = fly ~= nil, fly
    end
    if canFly then return MOUNT_UP + yards / (flySpeed or speeds.fly or 30) end
    local speed = (opts and opts.groundSpeed) or Route.GroundSpeed(data)
    local mountUp = speed <= RUN + 0.5 and 0 or MOUNT_UP
    return mountUp + yards * ((opts and opts.wind) or ((data and data.classic) and WALK_DETOUR or 1)) / speed
end

-- Public

local LEARN_SECONDS = 8   -- talking to a flight master to learn its path

local function Copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

-- The flight masters steps learn, added to set.
local function LearnedOn(steps, set)
    for i = 1, #steps do
        local s = steps[i]
        if s.nodeID and (s.kind == "learn" or s.learn) then set[s.nodeID] = true end
    end
    return set
end
Route.LearnedOn = LearnedOn

-- The trip with stops to learn flight masters, via = { id, name, p } or a
-- list of them in the order the trip meets them: the way to each, a step
-- to learn it, then on with its flight path known.
-- The legs' masters on the way, none of the trip's own stops: each says the
-- stop it comes before (none past the last), priced as the whole trip.
local function ViaAdvice(list, a1, a2, beforeID, t1, t2)
    local stops, seen, out = {}, {}, {}
    for i = 1, #list do stops[list[i].id] = true end
    local function Take(a, before, others)
        for _, p in ipairs(a and a.pickups or {}) do
            if not (stops[p.id] or seen[p.id]) then
                seen[p.id] = true
                if p.before == nil then p.before = before end
                if p.viaTotal then p.viaTotal = p.viaTotal + others end
                out[#out + 1] = p
            end
        end
    end
    Take(a1, beforeID, LEARN_SECONDS + t2)
    Take(a2, nil, t1 + LEARN_SECONDS)
    return #out > 0 and { pickups = out } or nil
end

local function ViaStop(route, dest, opts, start, known, listed)
    local L = ns.L
    local list = opts.via.id and { opts.via } or opts.via
    local via = list[1]
    local rest = {}
    for i = 2, #list do rest[#rest + 1] = list[i] end
    local here = Resolve(via.p)
    if not here then return nil end
    -- Each leg works out its masters on the way as the trip would (o.advise
    -- as asked), never one of the trip's own stops.
    local o = Copy(opts)
    o.via, o.start, o.known, o.listed, o.draw = nil, start, known or false, listed, nil
    o.skipLearn = Copy(opts.skipLearn or {})
    for i = 1, #list do o.skipLearn[list[i].id] = true end
    -- The leg there says what it reaches, the flight master, not the stop's name as a place.
    local reachText = (L["GPS_REACH_FLIGHT_FMT"]):format(via.name or "?")
    local s1, t1, a1 = route:Build({ name = via.name, mapID = here.m, x = here.x, y = here.y, step = reachText }, o)
    if not s1 then return nil end
    -- What the leg there learned is known on every leg after.
    local learned = LearnedOn(s1, {})
    for id in pairs(known or {}) do learned[id] = true end
    learned[via.id] = true
    o.start, o.known, o.startIndoors = here, known and learned or false, nil
    o.via = #rest > 0 and rest or nil
    local s2, t2, a2
    -- A stop already inside a zone goal: the trip ends there.
    if dest.zone and not o.via and WithinMap(here.m, dest.mapID) then
        s2, t2 = {}, 0
    else
        s2, t2, a2 = route:Build(dest, o)
    end
    if not s2 then return nil end
    local steps = {}
    for i = 1, #s1 do steps[#steps + 1] = s1[i] end
    steps[#steps + 1] = { kind = "learn", text = (L["GPS_STEP_LEARN_FMT"]):format(via.name or "?"),
                          mapID = here.m, x = here.x, y = here.y, go = here, arrive = here, sec = LEARN_SECONDS,
                          nodeID = via.id, reach = via.name, reachText = reachText }
    for i = 1, #s2 do steps[#steps + 1] = s2[i] end
    return steps, t1 + LEARN_SECONDS + t2, ViaAdvice(list, a1, a2, via.id, t1, t2)
end

-- Each spell's cooldown end from its last plain reading: in a fight Forever
-- answers the numbers secret (isActive stays plain), and comparing one threw
-- at every plan (2026-11-15). An active one never read is the global cooldown.
local spellCooldownEnds = {}

local function Cooldown(a)
    if a.item and C_Item and C_Item.GetItemCooldown then
        local ok, s, d = pcall(C_Item.GetItemCooldown, a.item)
        if ok and d and d > 5 then return mmax(0, s + d - GetTime()) end
    elseif a.id and C_Spell and C_Spell.GetSpellCooldown then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, a.id)
        if not (ok and cd and cd.duration) then return 0 end
        if issecretvalue and issecretvalue(cd.duration) then
            local ends = cd.isActive and spellCooldownEnds[a.id]
            return ends and mmax(0, ends - GetTime()) or 0
        end
        if cd.duration > 5 then
            spellCooldownEnds[a.id] = cd.startTime + cd.duration
            return mmax(0, cd.startTime + cd.duration - GetTime())
        end
    end
    return 0
end

-- Whether this character can use a teleport now.
local function Owns(a)
    if a.toy and PlayerHasToy then
        -- Engineering toys sit in every toy box: owned is not usable.
        if not PlayerHasToy(a.item) then return false end
        if C_ToyBox and C_ToyBox.IsToyUsable then
            local ok, usable = pcall(C_ToyBox.IsToyUsable, a.item)
            if ok and usable == false then return false end
        end
        return true
    end
    if a.item and C_Item and C_Item.GetItemCount then
        if (C_Item.GetItemCount(a.item) or 0) == 0 then return false end
        if C_Item.IsUsableItem then
            local ok, usable = pcall(C_Item.IsUsableItem, a.item)
            if ok and usable == false then return false end
        end
        return true
    end
    -- A spell this character can cast now: IsPlayerSpell sees
    -- through overrides and talent swaps where IsSpellKnown misses.
    local known = true
    if a.id and IsPlayerSpell then known = IsPlayerSpell(a.id)
    elseif a.id and IsSpellKnown then known = IsSpellKnown(a.id) end
    if not known then return false end
    -- A mage's teleport takes a rune: one in the bags, or the game casts
    -- it without (retail, the Legacy talent Reagent Economy).
    if a.class == "MAGE" and C_Item and C_Item.GetItemCount and (C_Item.GetItemCount(RUNE) or 0) == 0 then
        local usable = true
        if C_Spell and C_Spell.IsSpellUsable then usable = C_Spell.IsSpellUsable(a.id)
        elseif IsUsableSpell then usable = IsUsableSpell(a.id) end
        if issecretvalue and issecretvalue(usable) then return true end
        return usable and true or false
    end
    return true
end
Route.Owns = Owns

-- A dungeon's teleport (Mythic+, challenge mode): a spell on an 8 h cooldown.
function Route.IsDungeon(a)
    return not a.bind and not a.item and (a.cd or 0) >= DUNGEON_CD
end

-- Whether this character has a dungeon's teleport.
function Route.HasDungeon(data)
    for _, a in ipairs(data and data.abilities or {}) do
        if Route.IsDungeon(a) and Owns(a) then return true end
    end
    return false
end

-- Whether this character has a teleport now, the hearthstone's kind aside.
function Route.OwnsTeleport(data)
    local class, faction, race = Me()
    for _, a in ipairs(data and data.abilities or {}) do
        if Fits(a, class, faction, race) and Owns(a) then return true end
    end
    return false
end

-- The danger map weighed for a character, by how far each cell's creatures
-- are above it: { [continent] = { [cell] = weight } }, the same table while
-- level and map hold, so walks kept under it stay good.
local DANGER_GRADES = { { 8, 5 }, { 5, 2.5 }, { 3, 1.5 } }   -- levels above, weight
local dangerMemo = {}
local function DangerWeights(Npcs, level, faction)
    local threats = level and Npcs and Npcs.Threats and Npcs.Threats(faction)
    if not threats then return nil end
    if dangerMemo.threats == threats and dangerMemo.level == level then return dangerMemo.set end
    local set = {}
    for ci, cells in pairs(threats) do
        local out = {}
        for cell, at in pairs(cells) do
            for _, grade in ipairs(DANGER_GRADES) do
                if at - level >= grade[1] then
                    out[cell] = grade[2]
                    break
                end
            end
        end
        set[ci] = out
    end
    dangerMemo.threats, dangerMemo.level, dangerMemo.set = threats, level, set
    return set
end
Route.DangerWeights = DangerWeights

-- The flight masters this character knows: known, listed, names.
local function KnownSet(data)
    local known, listed, names = KnownFlightNodes(data)
    local recorded = Route.recordedKnown
    if data.classic then
        -- Forever's map listing marks every point discovered, learned
        -- or not: only what a flight master's own map showed counts.
        known = {}
        for k in pairs(recorded or {}) do known[k] = true end
    elseif known and recorded and next(recorded) then
        local merged = {}
        for k in pairs(known) do merged[k] = true end
        for k in pairs(recorded) do merged[k] = true end
        known = merged
    end
    return known, listed, names
end
Route.KnownSet = KnownSet

local function ByExtra(a, b) return a.extra < b.extra end
local function ByOrder(a, b) return a.order < b.order end

-- Flight points learned on the way without asking: the cheapest offers
-- first, while their extra time together stays within the budget (a share
-- of the trip, capped). A stop that costs nothing is always taken. Never
-- one the player dropped (opts.skipLearn), and on Forever only once this
-- character's learned points were recorded: before that every point looks
-- new. Taken offers leave the advice. Returns the steps and total.
function Route:TakeCheapLearns(dest, priced, advice, steps, total, opts, data)
    local recorded = Route.recordedKnown
    local trusted = not data.classic or (recorded and next(recorded) ~= nil)
    local budget = (opts.autoLearn and trusted) and math.min(AUTO_LEARN_CAP, total * AUTO_LEARN_SHARE) or 0
    local skip = opts.skipLearn
    local cands = {}
    for i = 1, #advice.pickups do
        local p = advice.pickups[i]
        p.order = i
        cands[#cands + 1] = p
    end
    if advice.learn then
        advice.learn.order = #advice.pickups + 1
        cands[#cands + 1] = advice.learn
    end
    local chosen, spent = {}, 0
    local usable = {}
    for i = 1, #cands do
        local c = cands[i]
        if c.extra and not (skip and skip[c.id]) then usable[#usable + 1] = c end
    end
    tsort(usable, ByExtra)
    for i = 1, #usable do
        local c = usable[i]
        local cost = mmax(0, c.extra)
        if #chosen < AUTO_LEARN_STOPS and spent + cost <= budget then
            chosen[#chosen + 1] = c
            spent = spent + cost
        end
    end
    -- Together they may cost more than their sum: the dearest goes until
    -- the whole trip fits.
    while #chosen > 0 do
        local via = {}
        for i = 1, #chosen do via[i] = chosen[i] end
        tsort(via, ByOrder)
        priced.via = via
        local viaSteps, viaTotal = self:Build(dest, priced)
        if viaSteps and viaTotal and viaTotal - total <= budget + 1 then
            local taken = {}
            for i = 1, #via do taken[via[i].id] = true end
            local keep = {}
            for i = 1, #advice.pickups do
                if not taken[advice.pickups[i].id] then keep[#keep + 1] = advice.pickups[i] end
            end
            advice.pickups = keep
            if advice.learn and taken[advice.learn.id] then advice.learn = nil end
            return viaSteps, viaTotal
        end
        chosen[#chosen] = nil
    end
    return steps, total
end

-- Route from the player to dest { name, mapID, x, y }: steps, total seconds,
-- advice { pickups, learn = { id, name, p, save, total } }; nil without data.
-- opts.autoLearn: learn cheap flight points on the way; opts.skipLearn: the
-- flight master ids the player dropped from this trip.
function Route:Build(dest, opts)
    opts = opts or {}
    local data = opts.data or ns.GPSData
    if not data then return nil end
    local goal = Resolve({ m = dest.mapID, x = dest.x, y = dest.y })
    if not goal then return nil end
    local Floors = ns.GPSFloors
    if not dest.zone and Floors and Floors.Goal then Floors.Goal(goal.ci, goal.wx, goal.wy) end
    local Nav = ns.GPSNav
    local start = opts.start
    if not start then
        local m = C_Map.GetBestMapForUnit("player")
        local ok, pos
        if m then ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player") end
        if ok and pos then
            local x, y = pos:GetXY()
            if x and (x ~= 0 or y ~= 0) then start = Resolve({ m = m, x = x, y = y }) end
        end
    end
    if not start then return nil end
    if opts.startIndoors and Floors and Floors.Indoors then Floors.Indoors(start.ci, start.wx, start.wy) end
    local gate = dest.zone and data.gates and data.gates[dest.mapID]
    -- A city with several ways in: the nearest.
    if gate and gate[1] then
        local best, bestD = gate[1], mhuge
        for _, p in ipairs(gate) do
            local d = p.ci == start.ci and (p.wx - start.wx) ^ 2 + (p.wy - start.wy) ^ 2 or mhuge
            if d < bestD then best, bestD = p, d end
        end
        gate = best
    end
    if gate then
        -- A city's gate stands for its middle (Undercity's lies underground).
        goal = Resolve({ m = gate.m, x = gate.x, y = gate.y, ci = gate.ci, wx = gate.wx, wy = gate.wy }) or goal
    elseif dest.zone and Nav and Nav.Ground then
        local wx, wy = Nav.Ground(goal.ci, goal.wx, goal.wy, ZONE_GROUND_CELLS)
        if wx then goal = { m = goal.m, x = goal.x, y = goal.y, ci = goal.ci, wx = wx, wy = wy } end
    end
    local known, listed, names
    if opts.known ~= nil then
        known, listed = opts.known or nil, opts.listed
    else
        known, listed, names = KnownSet(data)
        -- Learned on a trip's legs before this one (opts.learned).
        if known and opts.learned and next(opts.learned) then
            known = Copy(known)
            for id in pairs(opts.learned) do known[id] = true end
        end
    end
    Route.Settle(opts, start.ci)
    if opts.via then return ViaStop(self, dest, opts, start, known, listed) end
    local ctx = {
        start = start, goal = goal, data = data,
        faction = opts.faction or (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral",
        class = opts.class or (UnitClass and select(2, UnitClass("player"))) or nil,
        race = opts.race or (UnitRace and select(2, UnitRace("player"))) or nil,
        meets = opts.meets or Meets,
        canFly = opts.canFly,
        startIndoors = opts.startIndoors,
        flySpeed = opts.flySpeed,
        groundSpeed = opts.groundSpeed,
        hearth = opts.hearth,
        avoid = opts.avoid,
        flown = opts.flown,
        waitAt = opts.waitAt or (ns.GPSBoats and ns.GPSBoats.WaitAt),
        bindName = opts.bindName or (GetBindLocation and GetBindLocation()) or nil,
        known = known,
        listed = listed,
        nodeName = names and function(id) return names[id] end or nil,
        hasMarker = opts.hasMarker or MarkerPresent,
        cooldown = opts.cooldown or Cooldown,
        owns = opts.owns or Owns,
    }
    if ctx.canFly == nil or not ctx.groundSpeed then
        local ground, fly, here = Route.Riding(data)
        if ctx.canFly == nil then ctx.canFly, ctx.flySpeed = Route.TripFlies(fly, here, start, goal), fly end
        ctx.groundSpeed = ctx.groundSpeed or ground
    end
    local g = BuildGraph(ctx)
    -- A city on high is its gate up top, not any step onto its map.
    if dest.zone and not (gate and gate.up) then ZoneGoal(g, dest.mapID) end
    local path = Solve(g)
    -- No route reaches the goal itself: again, the walks to it ending near.
    if not path and g.nav and next(g.footless) then
        g.lost = true
        for key in pairs(g.footless) do g.walkSec[key], g.walkWind[key], g.least[key] = nil, nil, nil end
        path = Solve(g)
    end
    if not path then return nil end
    local cost = PathSeconds(g, path)
    local steps = Steps(g, path, dest.name, dest.step)
    -- opts.draw: "first" draws the walk set out on (and the last, into a
    -- zone goal), "all" every walk; else none, for a route to compare.
    if g.nav and opts.draw then DrawWalks(steps, start, opts.draw == "all", dest.zone) end
    local total = 0
    for i = 1, #steps do total = total + (steps[i].sec or 0) end
    local advice
    if opts.advise ~= false then
        local used = {}
        for i = 1, #steps do
            if steps[i].learn and steps[i].nodeID then used[steps[i].nodeID] = true end
        end
        advice = { pickups = Pickups(g, path, used), learn = BestToLearn(ctx, g, cost, used) }
        -- What each stop really costs: this trip built with it.
        local priced = Copy(opts)
        priced.advise, priced.start, priced.known, priced.listed, priced.draw = false, start, known or false, listed, nil
        local function Price(item)
            priced.via = item
            local _, t = self:Build(dest, priced)
            item.viaTotal = t
            item.extra = t and (t - total) or nil
        end
        for i = 1, #advice.pickups do Price(advice.pickups[i]) end
        local learn = advice.learn
        if learn then Price(learn) end
        steps, total = self:TakeCheapLearns(dest, priced, advice, steps, total, opts, data)
        if #advice.pickups == 0 and not advice.learn then advice = nil end
    end
    return steps, total, advice
end

-- Walks on WoW Forever's walking grid (Nav.lua)

local WALK_PATHS_KEPT = 512
local walkPaths, walkPathCount = {}, 0

-- Keyed under the grid's settings too (Nav.epoch): a way drawn around the
-- dangers of one route stays good once those settings come back, and the
-- other ways' trials in between never throw the shown route's ways out.
local function EndsKey(ci, sx, sy, tx, ty, near)
    return ci .. ":" .. mfloor(sx) .. ":" .. mfloor(sy) .. ":" .. mfloor(tx) .. ":" .. mfloor(ty) .. (near and (":n" .. near) or "")
end

local function WalkKey(ci, sx, sy, tx, ty, near)
    local Nav = ns.GPSNav
    -- Set out from where he stands: on the floor he is tracked on.
    local floor = Nav and Nav.TrackTag and Nav.TrackTag(ci, sx, sy) or ""
    return (Nav and Nav.epoch or 0) .. ":" .. EndsKey(ci, sx, sy, tx, ty, near) .. floor
end

-- The key a walk between two ends was last kept under: its floor tag is
-- the player's while it is searched, and gone once the player rides on.
local keptAs = {}
local function SpotKey(ci, sx, sy, tx, ty, near)
    local Nav = ns.GPSNav
    return (Nav and Nav.epoch or 0) .. ":" .. EndsKey(ci, sx, sy, tx, ty, near)
end
local function KeptPath(ci, sx, sy, tx, ty, near)
    local path = walkPaths[WalkKey(ci, sx, sy, tx, ty, near)]
    if path ~= nil then return path end
    local key = keptAs[SpotKey(ci, sx, sy, tx, ty, near)]
    return key and walkPaths[key]
end

function Route.ForgetWalkPaths() walkPaths, walkPathCount, keptAs = {}, 0, {} end

-- A walk still to be worked out, where the grid can work one out: the
-- straight line drawn meanwhile is a stand-in, no way to set out on.
function Route.WalkOwed(ci, sx, sy, tx, ty, near, ghost)
    local Nav = ns.GPSNav
    if not (Nav and Nav.Ensure(ci)) then return false end
    return Route.WalkPath(ci, sx, sy, tx, ty, true, near, ghost) == nil
end

-- The ways of the route on screen, by their ends alone: found whatever
-- settings the grid is under by then and however the kept walks have
-- turned over. A step's way is the stretch cut from the walk planned;
-- searched again between its ends it sets out on whichever floor lies
-- there (out of Undercity's sewers: over the ground above them, and the
-- map drew a straight line meanwhile, 2026-11-19).
local shown, shownFor = {}, nil

-- A step's ends as its walk is keyed, or nil for a step not walked.
local function StepEnds(steps, i, start)
    local s = steps[i]
    local a, b = s.from or (i > 1 and steps[i - 1].arrive) or start, s.go or s.arrive
    if s.kind == "travel" and not s.fly and a and b and a.wx and b.wx and a.ci == b.ci then
        return a.ci, a.wx, a.wy, b.wx, b.wy, s.near
    end
end

-- The kept ways of owner's steps become the shown ones; another owner's
-- go, and none (nil) clears them.
function Route.ShowWalks(owner, steps, start)
    local Floors = ns.GPSFloors
    if owner ~= shownFor then
        shown, shownFor = {}, owner
        if Floors and Floors.ForgetWalked then Floors.ForgetWalked() end
    end
    for i = 1, steps and #steps or 0 do
        local ci, sx, sy, tx, ty, near = StepEnds(steps, i, start)
        local path = ci and KeptPath(ci, sx, sy, tx, ty, near)
        if path then shown[EndsKey(ci, sx, sy, tx, ty, near)] = path end
        -- A spot the walk was cut at keeps its floor for any walk searched
        -- to or from it (the follower's, from wherever the player stands).
        local p = steps[i].go or steps[i].arrive
        if p and p.z and p.wx and Floors and Floors.Walked then Floors.Walked(p.ci, p.wx, p.wy, p.z) end
    end
end

-- The route's walks not drawn yet, drawn in order: the job after the
-- route shows. A step whose way is shown keeps it, never searched again.
function Route.DrawWalks(steps, start)
    for i = 1, #steps do
        local ci, sx, sy, tx, ty, near = StepEnds(steps, i, start)
        if ci and not shown[EndsKey(ci, sx, sy, tx, ty, near)] then
            DrawWalk(steps[i], steps[i].from or (i > 1 and steps[i - 1].arrive) or start)
        end
    end
end

local function KeepPath(key, path)
    if walkPathCount >= WALK_PATHS_KEPT then walkPaths, walkPathCount, keptAs = {}, 0, {} end
    walkPaths[key], walkPathCount = path, walkPathCount + 1
end

-- Yards so far at each vertex.
local function Cum(pts)
    local cum = { 0 }
    for v = 2, #pts / 2 do
        cum[v] = cum[v - 1] + msqrt((pts[2 * v - 1] - pts[2 * v - 3]) ^ 2 + (pts[2 * v] - pts[2 * v - 2]) ^ 2)
    end
    return cum
end

-- A drawn walk as a route keeps it (GPS.lua), nil when not drawn; KeepWalk
-- puts one back, so a way an earlier session found is not searched again.
-- KEPT_WALK_VER: kept in another layout or by another release of the GPS,
-- a walk is drawn again: a release's walk rules may differ (a route kept
-- through a reload brought back its walk to the hill over Azurelode Mine
-- after the fix, 2026-11-25).
-- KEPT_WALK_RULES fingerprints the walking code and grids (Nav.lua,
-- Floors.lua, the Walk files' sizes; tests/test_kept_walk_rules.lua holds
-- it to them): a change there finds kept walks again, in development too
-- (a walk out of a mine came back straight after its fix, 2026-11-25).
local KEPT_WALK_RULES = "7581f83a"
local KEPT_WALK_VER
do
    local Meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    KEPT_WALK_VER = "6:" .. KEPT_WALK_RULES .. ":" .. tostring(Meta and Meta("EasyFind_GPS", "Version") or "")
end
function Route.SaveWalk(ci, sx, sy, tx, ty, near)
    local path = shown[EndsKey(ci, sx, sy, tx, ty, near)]
    if path == nil then path = KeptPath(ci, sx, sy, tx, ty, near) end
    if path == nil then return nil end
    local w = { ver = KEPT_WALK_VER, ci = ci, sx = sx, sy = sy, tx = tx, ty = ty, near = near, none = not path or nil }
    if path then
        w.pts, w.len, w.time, w.jumps, w.through, w.doors = path.pts, path.len, path.time, path.jumps, path.through, path.doors
        w.zs = path.zs
    end
    return w
end

function Route.KeepWalk(w)
    if w.ver ~= KEPT_WALK_VER then return end
    local path = false
    if not w.none then
        path = { pts = w.pts, cum = Cum(w.pts), len = w.len, time = w.time, jumps = w.jumps, through = w.through,
                 doors = w.doors, zs = w.zs }
    end
    KeepPath(WalkKey(w.ci, w.sx, w.sy, w.tx, w.ty, w.near), path)
end

-- Up (1) or down (-1) a walk goes where floors stack (a tower's spiral),
-- by the heights known at its bends (zs); nil on the level. With it the
-- bend at the climb's foot (up: where its last rise starts; down: where its
-- first fall ends) and the one at its top.
local CLIMB_MIN = 12   -- yards: about two storeys
local CLIMB_GAP = 30   -- yards at most between two heights known on one climb
local function Climb(zs, n, cum)
    local first, last, low, fv, lv
    for v = 1, zs and n or 0 do
        local z = zs[v]
        if z then
            first, last, low = first or z, z, low and math.min(low, z) or z
            fv, lv = fv or v, v
        end
    end
    if not last then return nil end
    local dir = (last - low >= CLIMB_MIN and 1) or (first - last >= CLIMB_MIN and -1) or nil
    if not dir then return nil end
    local top = dir == 1 and lv or fv
    local foot, z = top, zs[top]
    local by = dir == 1 and -1 or 1
    for v = top + by, dir == 1 and 1 or n, by do
        local zv = zs[v]
        if zv then
            if zv > z + 1 or math.abs(cum[v] - cum[foot]) > CLIMB_GAP then break end
            foot, z = v, zv
        end
    end
    return dir, foot, top
end

-- A walk's way on foot: { pts (world yards, x y pairs), cum[vertex] (yards
-- so far), len (yards walked), time (running yards: swimming takes longer),
-- jumps (each drop that costs health: at, yards along it to its ledge, the
-- ledge x, y and its height h), through (each named floor it enters: at,
-- x, y, en its English name, name the client's), doors (from: whether it
-- sets out under a roof; each place it comes out into the open or goes
-- in: at, x, y, inside = under a roof from there on), zs (each bend's
-- height where floors stack: Climb) },
-- false when no way leads there, nil without walking data for ci. lazy:
-- nil too when it is not drawn yet; the planner draws, everything else
-- asks lazily and is told when it is there (the shown route's own ways
-- first, Route.ShowWalks). near: it ends within that many yards of
-- (tx, ty), as its step was priced (step.near). ghost: a ghost's walk to
-- its corpse, taking any drop (no fall damage), kept apart.
function Route.WalkPath(ci, sx, sy, tx, ty, lazy, near, ghost)
    local Nav = ns.GPSNav
    if not (Nav and Nav.Ensure(ci)) then return nil end
    if lazy and not ghost then
        local way = shown[EndsKey(ci, sx, sy, tx, ty, near)]
        if way then return way end
    end
    local key = ghost and "ghost:" .. EndsKey(ci, sx, sy, tx, ty, near) or WalkKey(ci, sx, sy, tx, ty, near)
    local path = walkPaths[key]
    if path == nil and not lazy then
        local limit
        if ghost then
            limit = Nav.DropLimit()
            Nav.SetDropLimit(mhuge)
        end
        local pts, _, time, jumps, levels, doors, zs = Nav.Path(ci, sx, sy, tx, ty, near and { near = near } or nil)
        if ghost then Nav.SetDropLimit(limit) end
        if pts then
            local cum = Cum(pts)
            local list, through
            for k = 1, jumps and #jumps or 0 do
                local v = mmax(1, jumps[k].v - 1)
                list = list or {}
                list[#list + 1] = { at = cum[v], x = pts[2 * v - 1], y = pts[2 * v], h = jumps[k].h }
            end
            for k = 1, levels and #levels or 0 do
                local v, l = levels[k].v, levels[k]
                if v then
                    through = through or {}
                    through[#through + 1] = { at = cum[v], x = pts[2 * v - 1], y = pts[2 * v], en = l.en, name = l.name, z = l.z }
                end
            end
            local roof
            if doors then
                roof = { from = doors.from }
                for k = 1, #doors do
                    local d = doors[k]
                    local v = d.v
                    local far = msqrt((d.x - pts[2 * v - 3]) ^ 2 + (d.y - pts[2 * v - 2]) ^ 2)
                    roof[k] = { at = cum[v - 1] + math.min(cum[v] - cum[v - 1], far), x = d.x, y = d.y, z = d.z, inside = d.inside }
                end
            end
            path = { pts = pts, cum = cum, len = cum[#cum], time = time or cum[#cum], jumps = list, through = through,
                     doors = roof, zs = zs and next(zs) and zs or nil }
        else
            path = false
        end
        KeepPath(key, path)
        if not ghost then keptAs[SpotKey(ci, sx, sy, tx, ty, near)] = key end
    end
    return path
end

-- Whether a walk with these doors (a drawn walk's .doors) is under a roof
-- `at` yards along it (at a door, as from there on); nil without them.
local function UnderRoof(doors, at)
    if not doors then return nil end
    local inside = doors.from
    for k = 1, #doors do
        if doors[k].at > at then break end
        inside = doors[k].inside
    end
    return inside
end

-- A walk as kept under the grid's settings now, nil when not drawn: what a
-- split reads, the plan's own walks and never the shown route's.
local function KeptWalk(ci, sx, sy, tx, ty, near)
    local Nav = ns.GPSNav
    if not (Nav and Nav.Ensure(ci)) then return nil end
    return KeptPath(ci, sx, sy, tx, ty, near)
end

-- The stretch of a drawn walk from `from` to `stop` yards along it, between
-- (sx, sy) and (ex, ey), kept as the walk between those: a piece of a split
-- walk is then followed and drawn without a search of its own.
local function KeepStretch(ci, path, from, stop, sx, sy, ex, ey, near)
    local pts, cum = path.pts, path.cum
    local out, ocum, zs = { sx, sy }, { 0 }, path.zs and {} or nil
    for v = 1, #pts / 2 do
        if cum[v] > from and cum[v] < stop then
            out[#out + 1], out[#out + 2] = pts[2 * v - 1], pts[2 * v]
            ocum[#ocum + 1] = cum[v] - from
            if zs then zs[#ocum] = path.zs[v] end
        end
    end
    out[#out + 1], out[#out + 2] = ex, ey
    ocum[#ocum + 1] = stop - from
    -- Its ledges too: a piece split again takes its jumps from here.
    local jumps
    for _, j in ipairs(path.jumps or {}) do
        if j.at >= from and j.at < stop then
            jumps = jumps or {}
            jumps[#jumps + 1] = { at = j.at - from, x = j.x, y = j.y, h = j.h }
        end
    end
    local through
    for _, l in ipairs(path.through or {}) do
        if l.at >= from and l.at < stop then
            through = through or {}
            through[#through + 1] = { at = l.at - from, x = l.x, y = l.y, en = l.en, name = l.name, z = l.z }
        end
    end
    local doors
    if path.doors then
        doors = { from = UnderRoof(path.doors, from) }
        for _, d in ipairs(path.doors) do
            if d.at > from and d.at < stop then
                doors[#doors + 1] = { at = d.at - from, x = d.x, y = d.y, z = d.z, inside = d.inside }
            end
        end
    end
    KeepPath(WalkKey(ci, sx, sy, ex, ey, near), { pts = out, cum = ocum, len = stop - from,
                                             time = path.time * (stop - from) / mmax(1, path.len), jumps = jumps,
                                             through = through, doors = doors, zs = zs and next(zs) and zs or nil })
end

-- Walks, zone by zone

local WALK_SAMPLE = 100    -- yards between zone readings along a walk
local WALK_MIN_RUN = 150   -- a zone crossed for less than this is no step
local ROOF_GAP = 200       -- open ground crossed for less between two roofs of a roofed city is a court of it
local BORDER_DIP = 1000    -- a zone left for less than this and come back to was never left
-- SWIM: a run's map while the way is swum; STEP: yards between water
-- readings; GAP: ground crossed for less between two swims is one swim's.
local SWIMS = { SWIM = "swim", STEP = 10, GAP = 40 }

local function PointWorld(p)
    if not p then return nil end
    if p.wx and p.ci then return p.ci, p.wx, p.wy end
    return WorldPos(p.m, p.x, p.y)
end

-- The spot `at` yards along a drawn walk.
function SWIMS.Spot(path, at)
    local pts, cum = path.pts, path.cum
    for v = 2, #cum do
        if at <= cum[v] then
            local seg = cum[v] - cum[v - 1]
            local t = seg > 0 and (at - cum[v - 1]) / seg or 0
            return pts[2 * v - 3] + t * (pts[2 * v - 1] - pts[2 * v - 3]), pts[2 * v - 2] + t * (pts[2 * v] - pts[2 * v - 2])
        end
    end
    return pts[#pts - 1], pts[#pts]
end

-- A drawn walk's swims, each { from, to } in yards along it and
-- WALK_MIN_RUN or longer; false with none. Read once a walk.
function SWIMS.Of(ci, path)
    if path.swims ~= nil then return path.swims end
    local Nav = ns.GPSNav
    local found = {}
    if Nav and Nav.OpenWater then
        local pts, cum = path.pts, path.cum
        local open
        for v = 2, #cum do
            local ax, ay, seg = pts[2 * v - 3], pts[2 * v - 2], cum[v] - cum[v - 1]
            local slices = mmax(1, mfloor(seg / SWIMS.STEP + 0.5))
            for s = 1, slices do
                local t = (s - 0.5) / slices
                if Nav.OpenWater(ci, ax + t * (pts[2 * v - 1] - ax), ay + t * (pts[2 * v] - ay)) then
                    local from, to = cum[v - 1] + (s - 1) / slices * seg, cum[v - 1] + s / slices * seg
                    if open and from - open.to < SWIMS.GAP then
                        open.to = to
                    else
                        open = { from = from, to = to }
                        found[#found + 1] = open
                    end
                end
            end
        end
    end
    local swims = {}
    for k = 1, #found do
        if found[k].to - found[k].from >= WALK_MIN_RUN then swims[#swims + 1] = found[k] end
    end
    path.swims = swims[1] and swims or false
    return path.swims
end

-- One walked step as a step per zone its way crosses, or nil when it stays
-- in one zone, no way on foot leads there, or its way is not drawn yet.
local function WalkPieces(step, from, data, env, first)
    local target = step.go or step.arrive
    local ci, fx, fy = PointWorld(from)
    local ci2, tx, ty = PointWorld(target)
    if not (ci and ci == ci2) then return nil end
    local path = KeptWalk(ci, fx, fy, tx, ty, step.near)
    if not path then return nil end
    step.jumps = path.jumps
    -- Cut by zone already: it stays as cut, wherever the player stands by
    -- the next pass (its jumps, above, are all a route kept needs back).
    if step.walkZone or step.swim then return nil end
    local pts, cum = path.pts, path.cum
    local runs = {}
    -- A long swim is one stretch from the water's edge to the landing,
    -- whatever zones the water lies in.
    local SWIM = SWIMS.SWIM
    local swims = not env.wholeWalks and SWIMS.Of(ci, path) or nil
    local function Swum(at)
        for k = 1, swims and #swims or 0 do
            if at >= swims[k].from and at < swims[k].to then return true end
        end
        return false
    end
    -- The continent names the zone around a city for the city's own points
    -- (Thunder Bluff's read as Mulgore, 2026-11-09): inside the map box of
    -- the city set out from, or walked to, a point is the city's. A city
    -- under a roof throughout (roofed: Undercity, Ironforge) holds only
    -- ground under one: open ground in its box is the land over it, so its
    -- stretch ends at the door the way leaves by (the sewers' pipe; the
    -- step ran on to the box's edge and drew the way outside on the city's
    -- plan, 2026-11-19), and begins at the one it enters by.
    local cities, roofed = {}, false
    if first and env.startCity then cities[#cities + 1] = env.startCity end
    if env.goalCity and not (env.startCity and env.startCity.map == env.goalCity.map) then
        cities[#cities + 1] = env.goalCity
    end
    for i = 1, #cities do roofed = roofed or cities[i].roofed == true end
    -- A roofed city's doors on this walk, its courts closed: open ground
    -- crossed for less than ROOF_GAP between two stretches under a roof is
    -- the city's still (the Ruins' court over Undercity, between its hall
    -- and its gate: the city ends at the gate).
    local roof
    if roofed and path.doors then
        local all = path.doors
        roof = { from = all.from }
        local k = 1
        while k <= #all do
            local out, back = all[k], all[k + 1]
            if not out.inside and back and back.inside and back.at - out.at < ROOF_GAP then
                k = k + 2
            else
                roof[#roof + 1] = out
                k = k + 1
            end
        end
    end
    local function Within(mapID, x, y)
        if not env.mapPos then return false end
        local mx, my = env.mapPos(ci, x, y, mapID)
        return mx ~= nil and mx >= 0 and mx <= 1 and my >= 0 and my <= 1
    end
    local atDoor
    local function Read(x, y, at)
        local map, name = env.zoneAt(ci, x, y)
        for i = 1, #cities do
            local city = cities[i]
            if map ~= city.map and Within(city.map, x, y) and not (city.roofed and UnderRoof(roof, at) == false) then
                map, name = city.map, city.name
                break
            end
        end
        -- zone: the one the water is entered in.
        local zone
        if Swum(at) then zone, map = map, SWIM end
        local run = runs[#runs]
        if map and (not run or run.map ~= map) then
            runs[#runs + 1] = { map = map, name = name or "?", at = at, x = x, y = y, door = atDoor and true or nil,
                                z = atDoor and atDoor.z or nil, zone = zone }
        end
    end
    -- Read at each bend, every WALK_SAMPLE yards between two, at a swim's
    -- two ends and at a roofed city's doors.
    local doors, door = roof or {}, 1
    local edges, edge = {}, 1
    for k = 1, swims and #swims or 0 do
        edges[#edges + 1], edges[#edges + 2] = swims[k].from, swims[k].to
    end
    local function Marks(upTo)
        while true do
            local d, e = doors[door], edges[edge]
            if d and d.at <= upTo and not (e and e < d.at) then
                atDoor = d
                Read(d.x, d.y, d.at)
                atDoor, door = nil, door + 1
            elseif e and e <= upTo then
                local x, y = SWIMS.Spot(path, e)
                Read(x, y, e)
                edge = edge + 1
            else
                break
            end
        end
    end
    for v = 1, #pts / 2 do
        if v > 1 then
            local ax, ay, seg = pts[2 * v - 3], pts[2 * v - 2], cum[v] - cum[v - 1]
            local extra = mfloor(seg / WALK_SAMPLE)
            for s = 1, extra do
                local t = s / (extra + 1)
                Marks(cum[v - 1] + t * seg)
                Read(ax + t * (pts[2 * v - 1] - ax), ay + t * (pts[2 * v] - ay), cum[v - 1] + t * seg)
            end
        end
        Marks(cum[v])
        Read(pts[2 * v - 1], pts[2 * v], cum[v])
    end
    -- A city's map reaches past its walls (Undercity's over the lake road):
    -- a city neither set out from (the first run) nor walked to (the last)
    -- is the zone's it lies in.
    do
        local goalMap = target.m
        local c = 1
        while c <= #runs do
            local run = runs[c]
            local own = (c == #runs and (run.map == goalMap or run.map == env.goalZone))
                or (c == 1 and first and env.startCity and env.startCity.map == run.map)
            if run.map ~= SWIM and env.isCity and env.isCity(run.map) and not own then
                table.remove(runs, c)
                if c == 1 then
                    if runs[1] then runs[1].at, runs[1].x, runs[1].y = 0, fx, fy end
                elseif runs[c] and runs[c].map == runs[c - 1].map then
                    table.remove(runs, c)
                end
            else
                c = c + 1
            end
        end
    end
    -- The continent reads a zone's edge as its neighbour's (the Great
    -- Lift's foot as The Barrens): a first stretch leading straight into the
    -- zone the player stands in, or the one a crossing lands in, never left it.
    local own = first and env.startZone
    if not first then own = from and from.m end
    if own and runs[2] and runs[1].map ~= own and runs[2].map == own then
        table.remove(runs, 1)
        runs[1].at, runs[1].x, runs[1].y = 0, fx, fy
    end
    -- A roofed city's own stretch: the one set out on, or the one walked to.
    local function OwnRoof(r)
        local run = runs[r]
        if not run then return false end
        local s, g = env.startCity, env.goalCity
        return (r == 1 and first and s ~= nil and s.roofed == true and s.map == run.map)
            or (r == #runs and g ~= nil and g.roofed == true and g.map == run.map)
    end
    -- A zone clipped for a few yards (a border the way runs along) is
    -- no step; its stretch joins the zone before it. A roofed city's own
    -- stretch ends at its door however short, and past the door set out
    -- by the land begins: a clipped zone there joins the one after it,
    -- and the walk's last stretch stays.
    local r = 1
    while r <= #runs and #runs > 1 do
        local stop = runs[r + 1] and runs[r + 1].at or path.len
        local pastDoor = r == 2 and OwnRoof(1)
        if stop - runs[r].at < WALK_MIN_RUN and not OwnRoof(r) and not (pastDoor and r == #runs) then
            local gone = table.remove(runs, r)
            if r == 1 then
                runs[1].at, runs[1].x, runs[1].y = 0, fx, fy
            elseif runs[r] and runs[r].map == runs[r - 1].map then
                table.remove(runs, r)
            elseif pastDoor and runs[r] then
                runs[r].at, runs[r].x, runs[r].y, runs[r].door, runs[r].z = gone.at, gone.x, gone.y, gone.door, gone.z
            end
        else
            r = r + 1
        end
    end
    -- Along a border the way crosses back and forth: a zone left for less
    -- than BORDER_DIP and come back to is one step. Never across a swim.
    do
        local k = 1
        while runs[k] do
            local back
            for j = k + 2, #runs do
                if runs[j - 1].map == SWIM or runs[j].at - runs[k + 1].at >= BORDER_DIP then break end
                if runs[j].map == runs[k].map then
                    back = j
                    break
                end
            end
            if back then
                for _ = k + 1, back do table.remove(runs, k + 1) end
            else
                k = k + 1
            end
        end
    end
    -- Setting out from inside a city: getting out of it is the first
    -- step, up to the way's first turn. Not from open ground in a roofed
    -- city's box: that is out of it already.
    local city = first and env.startCity
    if city and runs[1] and runs[1].map ~= city.map and #pts >= 4
       and cum[2] < (runs[2] and runs[2].at or path.len)
       and not (city.roofed and UnderRoof(roof, 0) == false) then
        runs[1].at, runs[1].x, runs[1].y = cum[2], pts[3], pts[4]
        table.insert(runs, 1, { map = city.map, name = city.name or "?", at = 0, x = fx, y = fy })
    end
    -- A zone goal is reached on entering it: the walk ends at its border,
    -- where the step before's stretch ends.
    local count = #runs
    local intoGoal = env.goalZone and count > 1 and runs[count].map == env.goalZone
    if intoGoal then count = count - 1 end
    local L = ns.L
    if count < 2 and not intoGoal then
        if not (runs[1] and runs[1].map == SWIM) then return nil end
        -- Swum from end to end: the step says so.
        local whole = {}
        for key, value in pairs(step) do whole[key] = value end
        whole.swim, whole.text = true, sformat(L["GPS_STEP_SWIM_NOTE_FMT"], step.text or "")
        return { whole }
    end
    -- One step per walk (the setting): only a zone goal's border ends it early.
    local firstRun = 1
    if env.wholeWalks then
        if not intoGoal then return nil end
        firstRun = count
        runs[count].at, runs[count].x, runs[count].y = 0, fx, fy
    end
    local out = {}
    for k = firstRun, count do
        local run, nxt = runs[k], runs[k + 1]
        local piece = {}
        for key, value in pairs(step) do piece[key] = value end
        local border = (k < count or intoGoal) and nxt or nil
        local stop = border and border.at or path.len
        piece.jumps = nil
        for _, j in ipairs(path.jumps or {}) do
            if j.at >= run.at and j.at < stop then
                piece.jumps = piece.jumps or {}
                piece.jumps[#piece.jumps + 1] = j
            end
        end
        if step.sec then piece.sec = step.sec * (stop - run.at) / path.len end
        local ex, ey = tx, ty
        if border then ex, ey = border.x, border.y end
        local straight = msqrt((ex - run.x) ^ 2 + (ey - run.y) ^ 2)
        piece.wind = straight > 5 and mmax(1, (stop - run.at) / straight) or nil
        local swum = run.map == SWIM
        piece.swim = swum or nil
        piece.walkZone = not swum and run.map or run.zone
        if border then
            -- Up to the border: done on entering the next zone. A swim's
            -- two ends are spots, its landing on the map of the land there.
            local ashore = border.map ~= SWIM
            local onMap = not swum and run.map or (ashore and border.map) or run.zone
            local mx, my
            if env.mapPos and onMap then mx, my = env.mapPos(ci, border.x, border.y, onMap) end
            -- A border the zone's own map cannot place: the walk stays whole.
            if env.mapPos and not mx then return nil end
            -- z: the walk's own floor there where floors stack (a door's).
            local spot = { ci = ci, wx = border.x, wy = border.y, m = onMap, x = mx, y = my, z = border.z }
            piece.mapID, piece.x, piece.y, piece.go, piece.arrive = onMap, mx, my, spot, spot
            piece.enter = not swum and ashore and border.map or nil
            -- Ends at a roofed city's door: the way past it is on other ground.
            piece.door = border.door
            piece.near = nil   -- a border is reached itself
            if env.wholeWalks then
                piece.text = step.text
            elseif swum then
                -- Back to the zone it left: across; else to where it lands.
                local left = runs[k - 1] and runs[k - 1].map or run.zone
                piece.text = border.map == left and L["GPS_STEP_SWIM_ACROSS"] or sformat(L["GPS_STEP_SWIM_TO_FMT"], border.name)
            elseif not ashore then
                piece.text = sformat(L["GPS_STEP_TO_WATER_FMT"], run.name)
            elseif k < count and env.isCity and env.isCity(run.map) then
                piece.text = (L["GPS_STEP_EXIT_FMT"]):format(run.name)
            else
                piece.text = (L["GPS_STEP_WALK_THROUGH_FMT"]):format(run.name, border.name)
            end
        elseif swum then
            piece.text = sformat(L["GPS_STEP_SWIM_NOTE_FMT"], step.text or "")
        end
        KeepStretch(ci, path, run.at, stop, run.x, run.y, ex, ey, piece.near)
        out[#out + 1] = piece
    end
    return out
end

local SEWERS = "Sewers"   -- Undercity's way in under the ruins, by its English name
local INTO_MIN = 30       -- yards: a walk starting at the sewers' mouth is not split there

-- A walk through a city's sewers says so: a step to their mouth, done when
-- the game names the place (the player saw no way in and took the route
-- for broken, 2026-11-17), then the rest of the walk.
local function SewerPieces(step, from, env)
    if step.enterSub or step.viaSewers then return nil end
    local target = step.go or step.arrive
    local ci, fx, fy = PointWorld(from)
    local ci2, tx, ty = PointWorld(target)
    if not (ci and ci == ci2) then return nil end
    local path = KeptWalk(ci, fx, fy, tx, ty, step.near)
    local into
    for _, l in ipairs(path and path.through or {}) do
        if l.en == SEWERS then
            into = l
            break
        end
    end
    if not into then return nil end
    local L = ns.L
    local rest = {}
    for key, value in pairs(step) do rest[key] = value end
    rest.viaSewers = into.name
    rest.text = sformat(L["GPS_STEP_VIA_FMT"], step.text or "", into.name)
    if into.at < INTO_MIN then return { rest } end
    local map = env.zoneAt and env.zoneAt(ci, into.x, into.y)
    local mx, my
    if map and env.mapPos then mx, my = env.mapPos(ci, into.x, into.y, map) end
    if not mx then return { rest } end
    local first = {}
    for key, value in pairs(step) do first[key] = value end
    -- z: the floor the walk enters them on, taken again by any walk
    -- searched to or from the mouth (Floors.Walked).
    local spot = { ci = ci, wx = into.x, wy = into.y, m = map, x = mx, y = my, z = into.z }
    first.mapID, first.x, first.y, first.go, first.arrive = map, mx, my, spot, spot
    first.text, first.enterSub, first.near, first.floor = sformat(L["GPS_STEP_INTO_FMT"], into.name), into.name, nil, nil
    first.door = nil   -- the rest's end, not the mouth
    first.jumps, rest.jumps = nil, nil
    for _, j in ipairs(path.jumps or {}) do
        local piece = j.at < into.at and first or rest
        piece.jumps = piece.jumps or {}
        piece.jumps[#piece.jumps + 1] = j
    end
    if step.sec then
        first.sec = step.sec * into.at / mmax(1, path.len)
        rest.sec = step.sec - first.sec
    end
    KeepStretch(ci, path, 0, into.at, fx, fy, into.x, into.y, nil)
    KeepStretch(ci, path, into.at, path.len, into.x, into.y, tx, ty, step.near)
    return { first, rest }
end

local CLIMB_SPLIT = 15    -- yards walked on each side of a climb's foot before it is a step of its own
local CLIMB_WINDS = 2.5   -- a climb walks this many times the ground it covers
-- The rule pieces are cut by: a route kept from an older one is planned again.
local CLIMB_RULE = 4
local ENTRY_MAX = 60      -- yards from a climb's foot looked along for the way in
local TOWER_YD = 15       -- a flight point this near a climb's top: the flight tower
local ZEPPELINS = { zeppelin = true, skyship = true }
local RIDES_FROM_TOP = { taxi = true, zeppelin = true, skyship = true }
local TOWER_WORDS = {
    flight = { to = "GPS_STEP_TO_FLIGHT_TOWER", down = "GPS_STEP_DOWN_FLIGHT_TOWER" },
    zeppelin = { to = "GPS_STEP_TO_ZEPPELIN_TOWER", down = "GPS_STEP_DOWN_ZEPPELIN_TOWER" },
}

local function TowerKind(ci, x, y, data, ride)
    if ride then return "zeppelin" end
    for _, n in pairs(data and data.nodes or {}) do
        if n.ci == ci and n.wx and (n.wx - x) ^ 2 + (n.wy - y) ^ 2 <= TOWER_YD * TOWER_YD then return "flight" end
    end
    return nil
end

-- A walk up or down stacked floors says so, as two steps where it has a
-- foot: "Walk to the flight tower", "Climb up the tower to Doras"; off the
-- top, "Go down the flight tower", then the rest (2026-12-05, Doras
-- atop Orgrimmar's tower). Up only to the destination or onto a ride from
-- the top; a climb not known as a tower splits only to the destination.
-- before, after: the steps either side.
local function ClimbPieces(step, from, env, data, before, after)
    if step.fly then return nil end
    local ci, fx, fy = PointWorld(from)
    local ci2, tx, ty = PointWorld(step.go or step.arrive)
    if not (ci and ci == ci2) then return nil end
    local path = KeptWalk(ci, fx, fy, tx, ty, step.near)
    if not path then return nil end
    local pts = path.pts
    local dir, footV, topV = Climb(path.zs, #pts / 2, path.cum)
    if not dir then return nil end
    -- A climb winds over itself (a tower's spiral, 6.5 times the ground it
    -- covers up Orgrimmar's, 3 down it): stairs or a ramp walked straight
    -- up are only the way there (Undercity's up to its auction house wound
    -- 1.2 to 2.2, 2026-12-07: "pointless notification").
    local walked = math.abs(path.cum[topV] - path.cum[footV])
    local across = math.sqrt((pts[2 * topV - 1] - pts[2 * footV - 1]) ^ 2 + (pts[2 * topV] - pts[2 * footV]) ^ 2)
    if walked < CLIMB_WINDS * across then return nil end
    -- And somewhere on it the walk passes over another floor.
    local Nav = ns.GPSNav
    if Nav and Nav.FloorUnder then
        local over = false
        for v = math.min(footV, topV), math.max(footV, topV) do
            local z = path.zs[v]
            if z and Nav.FloorUnder(ci, pts[2 * v - 1], pts[2 * v], z) then
                over = true
                break
            end
        end
        if not over then return nil end
    end
    -- Cut already (a route kept through a reload): its heights only.
    if step.climbSplit then
        if dir == 1 and not step.rise then step.rise = { top = path.zs[topV], foot = path.zs[footV] } end
        return nil
    end
    local cum = path.cum
    local function PointAlong(along)
        local s = 1
        while s < #pts / 2 - 1 and cum[s + 1] < along do s = s + 1 end
        local l = cum[s + 1] - cum[s]
        local f = l > 0 and math.min(1, math.max(0, (along - cum[s]) / l)) or 0
        return pts[2 * s - 1] + f * (pts[2 * s + 1] - pts[2 * s - 1]), pts[2 * s] + f * (pts[2 * s + 2] - pts[2 * s])
    end
    local L = ns.L
    local up = dir == 1
    local beside = up and after or (not up and before) or nil
    local ride = beside and RIDES_FROM_TOP[beside.kind] and beside.kind or nil
    if up and not (step.goalName or ride) then return nil end
    local kind = TowerKind(ci, pts[2 * topV - 1], pts[2 * topV], data, ride and ZEPPELINS[ride])
    -- The step to the tower ends at its way in, not at the ramp's first
    -- bend inside (the game's marker stood in the tower's middle): from the
    -- foot outward, the last square floors stack over. Down, the way out.
    local at = cum[footV]
    if Nav and Nav.Stacked then
        local by = up and -1 or 1
        local stop = up and math.max(0, at - ENTRY_MAX) or math.min(path.len, at + ENTRY_MAX)
        local a = at
        while (up and a - 1 >= stop) or (not up and a + 1 <= stop) do
            local x, y = PointAlong(a + by)
            if not Nav.Stacked(ci, x, y) then break end
            a = a + by
        end
        at = a
    end
    local fxv, fyv = PointAlong(at)
    local map = env.zoneAt and env.zoneAt(ci, fxv, fyv)
    local mx, my
    if map and env.mapPos then mx, my = env.mapPos(ci, fxv, fyv, map) end
    -- Only a climb the data names (a flight master's or a zeppelin's tower at
    -- its top) is a step of its own and worded as one: the grid cannot tell
    -- stairs from a ramp, and "Walk to the stairs", "Climb up to Ashenvale"
    -- led up Orgrimmar's ramp out (2026-12-09: "stop being so specific").
    local split = mx and at >= CLIMB_SPLIT and path.len - at >= CLIMB_SPLIT and kind
    -- The climb's top and foot heights: the beacon marks how far up it is.
    local rise = up and { top = path.zs[topV], foot = path.zs[footV] } or nil
    if not split then
        if kind and up and step.goalName then step.text = sformat(L["GPS_STEP_CLIMB_TOWER_FMT"], step.goalName) end
        -- The beacon's "yd up" too: a road out of Orgrimmar's Valley of
        -- Spirits that rises 25 yd read as a climb (2026-12-09).
        step.rise = kind and rise or nil
        return nil
    end
    local first, rest = {}, {}
    for key, value in pairs(step) do first[key], rest[key] = value, value end
    local spot = { ci = ci, wx = fxv, wy = fyv, m = map, x = mx, y = my }
    first.mapID, first.x, first.y, first.go, first.arrive = map, mx, my, spot, spot
    first.near, first.floor, first.door, first.goalName = nil, nil, nil, nil
    first.climbSplit, rest.climbSplit = CLIMB_RULE, CLIMB_RULE
    first.rise, rest.rise = nil, rise
    if up then
        first.text = L[TOWER_WORDS[kind].to]
        if step.goalName then
            rest.text = sformat(L["GPS_STEP_CLIMB_TOWER_FMT"], step.goalName)
        else
            rest.text = L["GPS_STEP_CLIMB_TOWER"]
        end
    else
        first.text = L[TOWER_WORDS[kind].down]
    end
    first.jumps, rest.jumps = nil, nil
    for _, j in ipairs(path.jumps or {}) do
        local piece = j.at < at and first or rest
        piece.jumps = piece.jumps or {}
        piece.jumps[#piece.jumps + 1] = j
    end
    if step.sec then
        first.sec = step.sec * at / mmax(1, path.len)
        rest.sec = step.sec - first.sec
    end
    KeepStretch(ci, path, 0, at, fx, fy, fxv, fyv, nil)
    KeepStretch(ci, path, at, path.len, fxv, fyv, tx, ty, step.near)
    return { first, rest }
end

-- Steps cut by an older climb rule: the route is planned again.
function Route.StaleClimbs(steps)
    for i = 1, steps and #steps or 0 do
        local cut = steps[i].climbSplit
        if cut and cut ~= CLIMB_RULE then return true end
    end
    return false
end

-- The grid's settings for a trip from continent ci, which every plan sets
-- for its own searches and leaves behind (a trial as with a parachute: any
-- drop): the GPS puts the shown route's back with this before a walk is
-- searched for it. Walks go around what this character should not walk
-- through (opts.level and opts.faction: the player's by default; on unless
-- opts.avoid.danger is false), keep to roads or not, and take drops up to
-- the character's own height (Jumps.lua), the safe one with jumps avoided.
function Route.Settle(opts, ci)
    local Nav = ns.GPSNav
    opts = opts or {}
    if Nav and Nav.SetDanger then
        local on = not (opts.avoid and opts.avoid.danger == false)
        Nav.SetDanger(on and DangerWeights(ns.Npcs, opts.level or (UnitLevel and UnitLevel("player")),
            opts.faction or (UnitFactionGroup and UnitFactionGroup("player"))) or nil)
        Nav.SetRoads(opts.avoid and opts.avoid.offroad)
    end
    if Nav and Nav.SetDropLimit then
        local J = ns.GPSJumps
        local jumps = not (opts.avoid and opts.avoid.jumps)
        Nav.SetDropLimit(jumps and (opts.dropLimit or (J and J.Limit(ci))) or nil)
    end
end

-- Each long walk as a step per zone crossed. env: zoneAt(ci, wx, wy) -> map, name;
-- mapPos(ci, wx, wy, mapID); isCity(mapID); startCity { map, name }; goalCity
-- { map, name }; goalZone; wholeWalks: a walk stays one step.
function Route.SplitWalks(steps, start, data, env)
    local out = {}
    for i = 1, #steps do
        local step = steps[i]
        local from = i == 1 and start or steps[i - 1].arrive
        -- The walk set out on: the first step, or its rest once the step
        -- into the sewers was cut off it. Split again (the pass after the
        -- other walks are drawn), that rest read without the city set out
        -- from was cut by the land's zones, a zone's step landing before
        -- "Exit Undercity" (2026-11-19).
        local first = i == 1 or (i == 2 and steps[1].enterSub ~= nil and step.viaSewers ~= nil)
        local pieces
        -- A ghost's walk to its corpse stays one step, from where it released.
        if Walked(step) and not step.corpse then pieces = WalkPieces(step, from, data, env, first) end
        pieces = pieces or { step }
        for n, piece in ipairs(pieces) do
            local sewer = Walked(piece) and not piece.corpse and SewerPieces(piece, from, env)
            local at = from
            for k, p in ipairs(sewer or { piece }) do
                local climb = Walked(p) and not p.corpse
                    and ClimbPieces(p, at, env, data, n == 1 and k == 1 and steps[i - 1] or nil,
                                    p.arrive == step.arrive and steps[i + 1] or nil)
                for _, c in ipairs(climb or { p }) do out[#out + 1] = c end
                at = p.arrive
            end
            from = piece.arrive
        end
    end
    return out
end

-- Feedback: a route as one line of text, which the dev replay reads back.

-- The steps as kind[:id]>map/seconds; a walk split by zone is one walk.
function Route.StepsCode(steps)
    local out = {}
    for i = 1, #steps do
        local s = steps[i]
        local a = s.arrive
        local sec = s.sec or 0
        sec = (sec == sec and sec < mhuge and sec > -mhuge) and mfloor(sec + 0.5) or -1
        local prev = out[#out]
        if s.kind == "travel" and prev and prev.kind == "travel" then
            prev.sec, prev.m = prev.sec + sec, a and a.m or prev.m
        else
            local id
            if s.kind == "taxi" then id = sformat("%s-%s", tostring(s.nodeID), tostring(s.toID))
            elseif s.kind == "teleport" then id = s.itemID and ("i" .. s.itemID) or tostring(s.spellID)
            elseif s.route then id = s.route .. "." .. (s.stop or 0) end
            out[#out + 1] = { kind = s.kind, id = id, m = a and a.m, sec = sec }
        end
    end
    for i = 1, #out do
        local o = out[i]
        out[i] = sformat("%s%s>%s/%d", o.kind, o.id and (":" .. o.id) or "", tostring(o.m or "?"), o.sec)
    end
    return tconcat(out, ",")
end

-- Sorted ids as 2-6.12 runs.
local function Runs(ids)
    tsort(ids)
    local out, i = {}, 1
    while i <= #ids do
        local j = i
        while ids[j + 1] == ids[j] + 1 do j = j + 1 end
        out[#out + 1] = j > i and (ids[i] .. "-" .. ids[j]) or tostring(ids[i])
        i = j + 1
    end
    return tconcat(out, ".")
end

-- Each walked step's way as the surfaces find it: d drawn, n no way on
-- foot, o still owed (a straight line on the map).
function Route.WalksCode(steps, start)
    local out = {}
    for i = 1, #steps do
        local ci, sx, sy, tx, ty, near = StepEnds(steps, i, start)
        if ci then
            local path = Route.WalkPath(ci, sx, sy, tx, ty, true, near, steps[i].corpse)
            out[#out + 1] = path and "d" or path == false and "n" or "o"
        end
    end
    return tconcat(out)
end

-- The drawn ways' outline, LINE_POINTS world spots at most.
local LINE_POINTS = 16
function Route.LineCode(steps, start)
    local all = {}
    for i = 1, #steps do
        local ci, sx, sy, tx, ty, near = StepEnds(steps, i, start)
        local path = ci and Route.WalkPath(ci, sx, sy, tx, ty, true, near, steps[i].corpse)
        for v = 1, path and #path.pts / 2 or 0 do
            all[#all + 1] = sformat("%d:%d", mfloor(path.pts[2 * v - 1] + 0.5), mfloor(path.pts[2 * v] + 0.5))
        end
    end
    if #all <= LINE_POINTS then return tconcat(all, ",") end
    local out = {}
    for k = 0, LINE_POINTS - 1 do out[k + 1] = all[1 + mfloor(k * (#all - 1) / (LINE_POINTS - 1) + 0.5)] end
    return tconcat(out, ",")
end

-- The report line: who planned the route, from where to where, with what,
-- and how it went. extra: { version, avoid, hearth }.
function Route.ReportCode(route, extra)
    local data = ns.GPSData
    local r = route and route.report or {}
    local from, dest = r.from or (route and route.from), route and route.dest
    if not (data and from and dest and dest.mapID) then return nil end
    extra = extra or {}
    local parts = { "efgps1" }
    local function Add(k, v)
        if v ~= nil and v ~= "" then parts[#parts + 1] = k .. "=" .. tostring(v) end
    end
    Add("v", extra.version)
    Add("g", data.classic and "forever" or "retail")
    Add("b", GetBuildInfo and select(2, GetBuildInfo()))
    Add("f", UnitFactionGroup and UnitFactionGroup("player"))
    Add("r", UnitRace and select(2, UnitRace("player")))
    Add("c", UnitClass and select(2, UnitClass("player")))
    Add("lvl", UnitLevel and UnitLevel("player"))
    if r.fly ~= nil then Add("fly", r.fly and 1 or 0) end
    Add("spd", sformat("%.1f", Route.GroundSpeed(data)))
    if from.m and from.x then Add("from", sformat("%d:%.4f:%.4f", from.m, from.x, from.y)) end
    Add("at", sformat("%d:%.1f:%.1f", from.ci, from.wx, from.wy))
    Add("to", sformat("%d:%.4f:%.4f", dest.mapID, dest.x or 0.5, dest.y or 0.5))
    local avoided = {}
    for k, on in pairs(extra.avoid or {}) do
        if on then avoided[#avoided + 1] = k end
    end
    tsort(avoided)
    Add("av", tconcat(avoided, "."))
    local h = extra.hearth
    if h and h.m then Add("hs", sformat("%d:%.4f:%.4f", h.m, h.x or 0.5, h.y or 0.5)) end
    local ids = {}
    for id in pairs(KnownSet(data) or {}) do
        if type(id) == "number" then ids[#ids + 1] = id end
    end
    Add("kn", Runs(ids))
    local own = {}
    for i = 1, #(data.abilities or {}) do
        local a = data.abilities[i]
        if (a.item or a.id) and Owns(a) then own[#own + 1] = a.item and ("i" .. a.item) or tostring(a.id) end
    end
    Add("own", tconcat(own, "."))
    Add("eta", r.total and mfloor(r.total + 0.5))
    Add("took", route.tookSec)
    Add("re", r.re)
    Add("via", r.via)
    -- why: what planned it last (new, moved, again, reload).
    Add("why", r.why)
    if route.steps and route.from and route.from.ci then
        Add("walks", Route.WalksCode(route.steps, route.from))
        Add("line", Route.LineCode(route.steps, route.from))
    end
    Add("st", r.steps or Route.StepsCode(route.steps or {}))
    Add("n", dest.name)   -- last: the name may hold spaces
    return tconcat(parts, " ")
end
