-- Flight times measured on this account: each hop between two flight
-- masters, timed from passing one to passing the next. The planner takes
-- them over the estimate from the path's length.
local EasyFind = EasyFind
local ns = EasyFind and EasyFind._ns
if not ns or select(2, ...).tooOld then return end

local Flights = {}
ns.GPSFlights = Flights

local PASS_YD = 60          -- a flight master this close below is passed
local LAND_YD = 120         -- where a flight starts or ends, the master this close
local SAMPLE_SECONDS = 1
local KEEP = 3              -- the last times of a hop kept; their middle one counts

local mfloor, mmax, tsort, sformat = math.floor, math.max, table.sort, string.format
local ticker, passes, startedAt
local Timer = {}            -- the flight timer, below

local function Store()
    local db = EasyFind.db
    if not db then return nil end
    db.gpsFlown = db.gpsFlown or {}
    return db.gpsFlown
end

local function Here()
    local m = C_Map.GetBestMapForUnit("player")
    if not m then return nil end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
    if not (ok and pos) then return nil end
    local ok2, ci, wp = pcall(C_Map.GetWorldPosFromMapPos, m, pos)
    if not (ok2 and wp) then return nil end
    local x, y = wp:GetXY()
    return ci, x, y
end

-- The flight master nearest (ci, x, y) within r yards, or nil.
local function NearestNode(ci, x, y, r)
    local nodes = ns.GPSData and ns.GPSData.nodes
    local best, bd = nil, r * r
    for id, n in pairs(nodes or {}) do
        if n.ci == ci and n.wx then
            local d = (n.wx - x) ^ 2 + (n.wy - y) ^ 2
            if d <= bd then best, bd = id, d end
        end
    end
    return best
end

local function Sample()
    if not (UnitOnTaxi and UnitOnTaxi("player")) then return end
    local ci, x, y = Here()
    if not ci then return end
    local id = NearestNode(ci, x, y, PASS_YD)
    if id and passes[#passes].id ~= id then
        passes[#passes + 1] = { id = id, t = GetTime() }
        Timer.Passed(id)
    end
end

local function Stop()
    if ticker then ticker:Cancel() end
    ticker = nil
end

local function Start()
    local ci, x, y = Here()
    local from = ci and NearestNode(ci, x, y, LAND_YD)
    if not from then return end
    startedAt = GetTime()
    passes = { { id = from, t = startedAt } }
    Stop()
    ticker = C_Timer.NewTicker(SAMPLE_SECONDS, Sample)
end

-- Landed: each hop flown, its time kept.
local function Land()
    Stop()
    if not passes then return end
    local ci, x, y = Here()
    local to = ci and NearestNode(ci, x, y, LAND_YD)
    if to and passes[#passes].id ~= to then passes[#passes + 1] = { id = to, t = GetTime() } end
    local store = Store()
    for k = 2, store and #passes or 0 do
        local key = passes[k - 1].id .. ">" .. passes[k].id
        local times = store[key] or {}
        times[#times + 1] = mfloor(passes[k].t - passes[k - 1].t + 0.5)
        while #times > KEEP do table.remove(times, 1) end
        store[key] = times
    end
    passes = nil
end

-- Seconds a hop from flight master a to b took on this account, or nil.
function Flights.Seconds(a, b)
    local store = EasyFind.db and EasyFind.db.gpsFlown
    local times = store and store[a .. ">" .. b]
    if not times or #times == 0 then return nil end
    local sorted = {}
    for i = 1, #times do sorted[i] = times[i] end
    tsort(sorted)
    return sorted[mfloor((#sorted + 1) / 2)]
end

-- ---- The flight timer: the time left to landing ----------------------------
-- The flight a press on the flight map sets out on: where it lands and each
-- hop's seconds, priced as the planner prices them. It counts down from the
-- takeoff and sets its clock afresh at each master passed on the way.
local TRIP_FRESH = 60       -- seconds a flight taken waits for its takeoff

-- A hop's seconds: flown on this account, else the data's, else its length
-- (or the straight line) at the continent's flight speed.
function Timer.LegSeconds(a, b)
    local measured = Flights.Seconds(a, b)
    if measured then return measured end
    local data = ns.GPSData
    if not data then return nil end
    if not Timer.legs then
        Timer.legs = {}
        for _, leg in ipairs(data.legs or {}) do
            Timer.legs[leg[1] .. ">" .. leg[2]], Timer.legs[leg[2] .. ">" .. leg[1]] = leg, leg
        end
    end
    local na, nb = data.nodes and data.nodes[a], data.nodes and data.nodes[b]
    local speed = (na and data.taxiByCi and data.taxiByCi[na.ci]) or (data.speeds and data.speeds.taxi) or 32
    local leg = Timer.legs[a .. ">" .. b]
    if leg then return leg[4] or (leg[3] or 0) / speed end
    if na and nb and na.ci == nb.ci and na.wx and nb.wx then
        return ((na.wx - nb.wx) ^ 2 + (na.wy - nb.wy) ^ 2) ^ 0.5 / speed
    end
    return nil
end

-- The flight to the flight map's slot: its hops from here, or nil.
function Timer.TripFor(slot)
    local mapID = GetTaxiMapID and GetTaxiMapID()
    if not (mapID and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and Enum and Enum.FlightPathState) then return nil end
    local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, mapID)
    if not (ok and list) then return nil end
    local bySlot, here = {}, nil
    for i = 1, #list do
        local n = list[i]
        if n.slotIndex then bySlot[n.slotIndex] = n end
        if n.state == Enum.FlightPathState.Current then here = n end
    end
    local dest = bySlot[slot]
    if not (here and here.nodeID and dest and dest.nodeID) then return nil end
    local ids = { here.nodeID }
    for hop = 1, (GetNumRoutes and TaxiGetNodeSlot) and GetNumRoutes(slot) or 0 do
        local n = bySlot[TaxiGetNodeSlot(slot, hop, false)]
        if n and n.nodeID and n.nodeID ~= ids[#ids] then ids[#ids + 1] = n.nodeID end
    end
    if ids[#ids] ~= dest.nodeID then ids[#ids + 1] = dest.nodeID end
    local legs, total = {}, 0
    for i = 2, #ids do
        local sec = Timer.LegSeconds(ids[i - 1], ids[i])
        if not sec then return nil end
        legs[#legs + 1] = { a = ids[i - 1], b = ids[i], sec = sec }
        total = total + sec
    end
    return { name = dest.name, legs = legs, total = total }
end

function Flights.TimerOn()
    local db = EasyFind.db
    return not (db and db.gpsFlightTimer == false)
end

-- Seconds left to landing on the flight under way, or nil.
function Flights.Remaining()
    local trip = Timer.trip
    if not (trip and trip.endsAt) then return nil end
    return mmax(0, trip.endsAt - GetTime())
end

function Flights.Clock(sec)
    sec = mfloor(sec + 0.5)
    local h, m, s = mfloor(sec / 3600), mfloor(sec / 60) % 60, sec % 60
    if h > 0 then return sformat("%d:%02d:%02d", h, m, s) end
    return sformat("%d:%02d", m, s)
end

-- The box's line for the flight under way, or nil.
function Flights.LandingLine()
    local left = Flights.TimerOn() and Flights.Remaining()
    if not left then return nil end
    return sformat(ns.L["GPS_FLIGHT_LANDING_FMT"], Flights.Clock(left))
end

-- Kept through a reload: the landing as the server's clock reads it.
function Timer.Save()
    local db = EasyFind.db
    if not db then return end
    local trip, left = Timer.trip, Flights.Remaining()
    db.gpsFlightNow = left and { name = trip.name, legs = trip.legs, endsAt = time() + left } or nil
end

function Timer.Passed(id)
    local trip = Timer.trip
    if not (trip and trip.endsAt) then return end
    for k = 1, #trip.legs do
        if trip.legs[k].a == id then
            local left = 0
            for j = k, #trip.legs do left = left + trip.legs[j].sec end
            trip.endsAt = GetTime() + left
            Timer.Save()
            return
        end
    end
end

-- The countdown in the arrow's box while it shows; else in a box of its own
-- where the arrow's sits.
function Timer.Show()
    local Arrow, Pin = ns.GPSArrow, ns.GPSWorldPin
    local line = Flights.LandingLine()
    if not line or not Pin or (Arrow and Arrow.ShowsPlate()) then
        if Timer.box then Timer.box:Hide() end
        return
    end
    local box = Timer.box
    if not box then
        box = Pin.NewPlate(UIParent)
        box:EnableMouse(false)
        box:SetFrameStrata("LOW")
        Timer.box = box
    end
    Pin.FillPlate(box, Timer.trip.name or "", line, "", "")
    if Arrow then Arrow.PlaceBox(box) end
    box:Show()
end

function Timer.Tick()
    if not (UnitOnTaxi and UnitOnTaxi("player")) then return Timer.End() end
    Timer.Show()
end

function Timer.Run()
    if Timer.ticker then Timer.ticker:Cancel() end
    Timer.ticker = C_Timer.NewTicker(SAMPLE_SECONDS, Timer.Tick)
    Timer.Show()
end

function Timer.Begin()
    local trip = Timer.trip
    if not (trip and trip.takenAt and GetTime() - trip.takenAt <= TRIP_FRESH) then
        Timer.trip = nil
        return
    end
    trip.endsAt = GetTime() + trip.total
    Timer.Save()
    Timer.Run()
end

function Timer.End()
    if Timer.ticker then Timer.ticker:Cancel() end
    Timer.ticker, Timer.trip = nil, nil
    Timer.Save()
    if Timer.box then Timer.box:Hide() end
end

-- Mid-flight after a reload: the saved landing, while it is still ahead.
function Timer.Resume()
    local db = EasyFind.db
    local saved = db and db.gpsFlightNow
    if not saved then return end
    local left = (saved.endsAt or 0) - time()
    if not (UnitOnTaxi and UnitOnTaxi("player")) or left <= 0 then
        db.gpsFlightNow = nil
        return
    end
    Timer.trip = { name = saved.name, legs = saved.legs or {}, endsAt = GetTime() + left }
    Timer.Run()
end
Flights._Timer = Timer   -- tests

if TakeTaxiNode then
    hooksecurefunc("TakeTaxiNode", function(slot)
        local trip = Timer.TripFor(slot)
        if trip then trip.takenAt = GetTime() end
        Timer.trip = trip
    end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_CONTROL_LOST")
frame:RegisterEvent("PLAYER_CONTROL_GAINED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        Timer.Resume()
    elseif event == "PLAYER_CONTROL_LOST" then
        -- The client takes control a moment before the flight begins.
        C_Timer.After(0.5, function()
            if UnitOnTaxi and UnitOnTaxi("player") then
                Start()
                Timer.Begin()
            end
        end)
    else
        if passes then Land() end
        Timer.End()
    end
end)

-- The route's next flight on the flight master's map: its landing ringed,
-- for a player who takes flights by hand (auto-fly takes it outright).
-- Our own frame over the game's node, gone when the map closes.
local Mark = { RING = "Interface\\AddOns\\EasyFind_GPS\\textures\\clock-ring", SIZE = 44 }
Flights.Mark = Mark

function Mark.Pin(slot, nodeID)
    local map = FlightMapFrame
    if map and map:IsShown() and map.EnumeratePinsByTemplate then
        for pin in map:EnumeratePinsByTemplate("FlightMap_FlightPointPinTemplate") do
            local data = pin.taxiNodeData
            if data and (data.slotIndex == slot or data.nodeID == nodeID) then return pin end
        end
    end
    local button = slot and _G["TaxiButton" .. slot]
    return button and button:IsShown() and button or nil
end

function Mark.Ring()
    if Mark.frame then return Mark.frame end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(Mark.SIZE, Mark.SIZE)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints()
    tex:SetTexture(Mark.RING)
    tex:SetBlendMode("ADD")
    tex:SetVertexColor(1, 0.82, 0.2)
    local pulse = f:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.35)
    fade:SetToAlpha(1)
    fade:SetDuration(0.6)
    f:SetScript("OnShow", function() pulse:Play() end)
    f:SetScript("OnHide", function() pulse:Stop() end)
    f:Hide()
    Mark.frame = f
    return f
end

function Mark.Hide()
    if Mark.frame then Mark.frame:Hide() end
end

-- list: the flight map's nodes (C_TaxiMap.GetAllTaxiNodes).
function Mark.Show(route, list)
    local GPS = ns.GPS
    local ride = route and GPS and GPS.NextRide and GPS.NextRide(route)
    local slot
    for i = 1, ride and #list or 0 do
        if list[i].nodeID == ride.toID then slot = list[i].slotIndex end
    end
    local pin = slot and Mark.Pin(slot, ride.toID)
    if not pin then return Mark.Hide() end
    local ring = Mark.Ring()
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", pin, "CENTER")
    ring:Show()
end

Mark.closer = CreateFrame("Frame")
Mark.closer:SetScript("OnEvent", Mark.Hide)
if ns.Utils and ns.Utils.RegisterEventIfValid then ns.Utils.RegisterEventIfValid(Mark.closer, "TAXIMAP_CLOSED") end
