-- EasyFind GPS: beside TomTom, both ways, each a setting of its own.
-- Follow: directions to the waypoint TomTom's arrow points at.
-- Send: a TomTom waypoint where a route of the GPS's own ends.
local ns = EasyFind and EasyFind._ns
if not ns or select(2, ...).tooOld then return end
local GPS = ns.GPS
if not GPS then return end
local L, Utils = ns.L, ns.Utils
local IsAddOnLoaded = C_AddOns and C_AddOns.IsAddOnLoaded

local OURS = "EasyFind"      -- the "from" of a waypoint sent
local LED = "tomtom"         -- the leader of a route's end TomTom gave
local QUEST = "quest"        -- of one the quest followed gave: nobody asked for it

-- target: what TomTom's arrow is on; sent: the target last led to;
-- own: the waypoint sent; ready: in the world; faded: TomTom's arrow
local Link = { WAIT = 0.5 }
GPS.TomTom = Link

local function DB() return EasyFind.db or {} end

-- TomTom itself: another addon may stand in under its name.
function Link.Present()
    return IsAddOnLoaded ~= nil and IsAddOnLoaded("TomTom") and type(TomTom) == "table"
        and type(TomTom.SetCrazyArrow) == "function"
end

function Link.Follows() return DB().gpsFollowTomTom == true end
function Link.Sends() return DB().gpsSendTomTom == true end
function Link.HidesArrow() return DB().gpsHideTomTomArrow ~= false end

local function Running()
    local route = GPS.CurrentRoute()
    return route and route.dest and not route.arrived and route or nil
end

local function Led(route) return route ~= nil and route.dest.leader == LED end

local function At(dest, uid)
    return dest.mapID == uid[1] and dest.x ~= nil and math.abs(dest.x - uid[2]) < 1e-5 and math.abs(dest.y - uid[3]) < 1e-5
end

-- The extension of the addon that set a waypoint: its "from", or its
-- "source" (an older TomTom keeps that apart).
local EXTENSION_OF = { rxpguides = "restedxp" }
local function SenderID(uid)
    local from = uid.from ~= "?" and uid.from or uid.source
    if type(from) ~= "string" then return nil end
    from = from:lower()
    return EXTENSION_OF[from] or from
end

-- A waypoint to lead to: never our own, a corpse, or one whose sender has
-- an extension that leads the GPS itself (its "leads" action).
function Link.Wanted(uid)
    if type(uid) ~= "table" or uid.corpse or uid.from == OURS then return false end
    if not (type(uid[1]) == "number" and type(uid[2]) == "number" and type(uid[3]) == "number") then return false end
    local API = EasyFind.API
    local id = SenderID(uid)
    if id and API.HasAction(id, "leads") and API.CallAction(id, "leads") then return false end
    -- The quest a route's step borrowed the game's arrow for.
    local route = Running()
    return not (uid.from == "TomTom/poi" and route and route.questTracked)
end

local function Place(uid)
    local title = type(uid.title) == "string" and uid.title:match("^[^\n]+")
    return { name = title or ns.GPSMapClick.PointName(uid[1], uid[2], uid[3]),
             mapID = uid[1], x = uid[2], y = uid[3], leader = LED }
end

-- ==== TomTom's arrow, out of sight while the GPS leads to its waypoint ======

local busy
local function KeepFaded(frame, alpha)
    if busy or not Link.faded or not alpha or alpha <= 0 then return end
    busy = true
    frame:SetAlpha(0)
    frame:EnableMouse(false)
    busy = false
end

-- Its frame stays shown: its own updates clear a waypoint reached.
function Link.Fade()
    local arrow = TomTomCrazyArrow
    if not (Link.hooked and arrow) then return end
    local route = Running()
    local on = Link.Follows() and Link.HidesArrow() and Led(route) and not route.untracked
        and DB().gpsArrow ~= false and route.steps ~= nil and #route.steps > 0
    if on == (Link.faded == true) then return end
    if on and not Link.fadeHooked then
        Link.fadeHooked = true
        hooksecurefunc(arrow, "SetAlpha", KeepFaded)
    end
    Link.faded = on
    local look = TomTom.db and TomTom.db.profile and TomTom.db.profile.arrow or {}
    busy = true
    arrow:SetAlpha(on and 0 or look.alpha or 1)
    busy = false
    arrow:EnableMouse(not on and not look.noclick)
end

-- ==== following =============================================================

function Link.Sync()
    Link.due = nil
    if not (Link.hooked and Link.ready) then return end
    if GPS:IsPlanning() then return Link.Later() end
    local target, route = Link.target, Running()
    if not Link.Follows() then
        Link.sent = nil
        return
    end
    if not target then
        -- Only a waypoint led to since login: one kept from before may yet be set again.
        if Link.sent and Led(route) then GPS:Clear({ auto = true }) end
        Link.sent = nil
        return
    end
    if target == Link.sent or not Link.Wanted(target) then return end
    -- A route the player asked for is reached first.
    if route and not Led(route) and route.dest.leader ~= QUEST then return end
    Link.sent = target
    if route and At(route.dest, target) then return end
    EasyFind.API.CallAction("gps", "navigate", Place(target), { quiet = true })
end

function Link.Later()
    if Link.due then return end
    Link.due = true
    Utils.SafeAfter(Link.WAIT, Link.Sync)
end

-- ==== sending ===============================================================

function Link.Unsend()
    local own = Link.own
    Link.own = nil
    if own then TomTom:RemoveWaypoint(own) end
end

function Link.Send()
    if not Link.hooked then return end
    local route = Running()
    local dest = Link.Sends() and route and not Led(route) and route.dest or nil
    if dest and not (dest.mapID and dest.x and dest.y) then dest = nil end
    if dest and Link.own and At(dest, Link.own) then return end
    Link.Unsend()
    if not dest then return end
    local uid = TomTom:AddWaypoint(dest.mapID, dest.x, dest.y,
        { title = dest.name, from = OURS, persistent = false, silent = true, crazy = true })
    -- TomTom gives back a waypoint already there: not ours to remove.
    if type(uid) == "table" and uid.from == OURS then Link.own = uid end
end

-- ==== TomTom's news =========================================================

-- Every TomTom version sets and drops its arrow's waypoint through these.
function Link.Hook()
    if Link.hooked or not Link.Present() then return end
    Link.hooked = true
    hooksecurefunc(TomTom, "SetCrazyArrow", function(_, uid)
        Link.target = uid
        Link.Later()
    end)
    hooksecurefunc(TomTom, "RemoveWaypoint", function(_, uid)
        if uid == nil then return end
        if uid == Link.own then Link.own = nil end
        if uid ~= Link.target then return end
        Link.target = nil
        Link.Later()
    end)
    if TomTom.ClearCrazyArrowPoint and TomTom.IsCrazyArrowEmpty then
        hooksecurefunc(TomTom, "ClearCrazyArrowPoint", function()
            if not TomTom:IsCrazyArrowEmpty() then return end
            Link.target = nil
            Link.Later()
        end)
    end
end

function Link.Changed()
    Link.Send()
    Link.Fade()
    Link.Later()
end

EasyFind.API.On("gps", "routeStarted", function(dest)
    -- Another way than TomTom's: its waypoint is led to again after it.
    local leader = type(dest) == "table" and dest.leader
    if leader ~= LED and leader ~= QUEST then Link.sent = nil end
    Link.Send()
end)
-- Arrived or put away: the route goes after this news, so a frame later.
local function Over() Utils.SafeAfter(0, Link.Changed) end
EasyFind.API.On("gps", "arrived", Over)
EasyFind.API.On("gps", "routeCleared", Over)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == "TomTom" then Link.Hook() end
        return
    end
    Link.Hook()
    if not Link.hooked then return events:UnregisterAllEvents() end
    Utils.SafeAfter(1, function()
        Link.ready = true
        Link.Changed()
    end)
end)
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Link.Hook()

-- ==== settings ==============================================================

-- The settings page's rows, only with TomTom there.
Link.ROWS = { "tomtomFollow", "tomtomHide", "tomtomSend" }
function Link.AddRows(Check)
    if not Link.Present() then return end
    local function Set(key, value)
        if EasyFind.db then EasyFind.db[key] = value end
        Link.Changed()
    end
    Check("tomtomFollow", L["GPS_TOMTOM_FOLLOW"], L["GPS_TOMTOM_FOLLOW_TT"], Link.Follows,
        function(on) Set("gpsFollowTomTom", on or nil) end)
    Check("tomtomHide", L["GPS_TOMTOM_HIDE"], L["GPS_TOMTOM_HIDE_TT"], Link.HidesArrow,
        function(on) Set("gpsHideTomTomArrow", Utils.OffOrNil(on)) end, nil, true)
    Check("tomtomSend", L["GPS_TOMTOM_SEND"], L["GPS_TOMTOM_SEND_TT"], Link.Sends,
        function(on) Set("gpsSendTomTom", on or nil) end)
end
