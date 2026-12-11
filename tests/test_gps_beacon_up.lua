-- A destination up a tower: the game's marker stands on the ground under
-- it, so pulses of light climb the beacon's beam (2026-12-05). They are
-- part of the beacon: none while it is off the screen ("its showing the
-- chevrons when the beacon isn't in view"), and they run as one endless
-- stream, fading in at the bottom and out at the top.
local H = require("Harness")

-- A frame or texture that takes any call; shown state and text kept.
local function Stub()
    local o = { shown = true, kids = {}, anims = {} }
    return setmetatable(o, { __index = function(_, k)
        if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
        if k == "GetText" then return function(self) return self.text end end
        if k == "SetText" then return function(self, v) self.text = v end end
        if k == "GetCenter" then return function() return 500, 400 end end
        if k == "GetAlpha" then return function() return 1 end end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k == "IsPlaying" then return function() return false end end
        if k == "GetStringWidth" or k == "GetStringHeight" or k == "GetWidth" or k == "GetHeight" then
            return function() return 10 end
        end
        if k == "CreateAnimationGroup" then
            return function(self)
                local g = Stub()
                g.SetLooping = function(gs, how) gs.looping = how end
                g.CreateAnimation = function(gs, kind)
                    local a = Stub()
                    a.kind = kind
                    a.SetFromAlpha = function(as, v) as.from = v end
                    a.SetToAlpha = function(as, v) as.to = v end
                    a.SetOffset = function(as, x, y) as.dx, as.dy = x, y end
                    gs.anims[#gs.anims + 1] = a
                    return a
                end
                self.anims[#self.anims + 1] = g
                return g
            end
        end
        if type(k) == "string" and k:match("^Create") then
            return function(self)
                local c = Stub()
                self.kids[#self.kids + 1] = c
                return c
            end
        end
        if k == "GetName" or k == "GetChildren" or k == "GetRegions" then return function() return nil end end
        if k == "AddMaskTexture" then return function(self) self.masked = true end end
        if k == "SetScale" then return function(self, v) self.scale = v end end
        if k == "SetTextColor" then return function(self, r, g, b) self.color = { r, g, b } end end
        return function() end
    end })
end

local function Load(db, light)
    local env = H.newEnv()
    local ns = H.newNs(env)
    if light then
        ns.Results = { GetActiveTheme = function() return { lightTheme = true } end }
        ns.TEXT_PRIMARY = { 0.1, 0.1, 0.1 }
    end
    env.EasyFind = { _ns = ns, db = db or {} }
    local world = { clamped = false, host = Stub() }
    local climb = { kind = "travel", text = "Climb up the tower to Doras", rise = { top = 62, foot = 36 } }
    local route = { steps = { climb }, active = 1 }
    env.CreateFrame = function() return Stub() end
    env.UIParent = Stub()
    env.hooksecurefunc = function() end
    env.IsIndoors = function() return false end
    env.C_SuperTrack = { IsSuperTrackingUserWaypoint = function() return true end }
    env.C_Navigation = {
        GetFrame = function() return world.host end,
        WasClampedToScreen = function() return world.clamped end,
        GetDistance = function() return 120 end,
    }
    ns.Caps = { forever = true }
    ns.L = setmetatable({ GPS_UP_FMT = "%s up" }, { __index = function(_, k) return k end })
    ns.Utils = { PostHook = function() end, AttachDelayedTooltip = function() end }
    ns.ApplyThemeFill = function() end
    ns.ClassicTreePiece = function() return nil end
    ns.GPS = {
        CurrentRoute = function() return route end,
        ShownRoute = function() return route end,
        PlayerWorldPos = function() return 1, 1660, -4350 end,
        DistanceText = function(yd) return ("%d yd"):format(yd) end,
        ArrowBoxShown = function() return false end,
    }
    ns.GPSNav = { TrackHeight = function() return world.height end }
    ns.GPSArrow = { Guiding = function() return true end }
    ns.GPSFollow = { AtBuilding = function() return false end }
    H.loadModule("WorldPin.lua", env, ns)
    return ns.GPSWorldPin, world
end

local tests = {}

function tests.inView_theChevronsShowWithTheHeight()
    local WorldPin = Load()
    WorldPin:Refresh()
    H.assertTrue(WorldPin._up:IsShown(), "shown with the beacon")
    -- A plate as the step's (2026-12-05: "why doesnt it match ... our blurbs").
    H.assertTrue(WorldPin._up.tag:IsShown())
    H.assertEq(WorldPin._up.tag.text:GetText(), "26 yd up")
    local plated = false
    for _, p in ipairs(WorldPin._plates) do plated = plated or p == WorldPin._up.tag end
    H.assertTrue(plated, "painted with the plates on a theme change")
end

function tests.offTheScreen_noChevrons()
    local WorldPin, world = Load()
    WorldPin:Refresh()
    world.clamped = true
    WorldPin:Refresh()
    H.assertFalse(WorldPin._up:IsShown(), "the beacon is at the screen's edge: no pulses there")
    H.assertFalse(WorldPin._up.tag:IsShown(), "nor its height")
end

function tests.onTheDeck_noChevrons()
    local WorldPin, world = Load()
    world.height = 61
    WorldPin:Refresh()
    H.assertFalse(WorldPin._up:IsShown(), "1 yd below the top")
    H.assertFalse(WorldPin._up.tag:IsShown())
end

-- Pulses of light up the beam (his pick, 2026-12-05), moved as the wisps
-- are: one strip slides up one gap a loop under a fixed fade, nothing
-- faded by animation (the chevrons' alpha restart flashed: "skipping").
function tests.thePulses_slideOneGapALoop_underAFixedFade()
    local WorldPin = Load()
    WorldPin:Refresh()
    local strip = WorldPin._up.strip
    H.assertNotNil(strip, "the strip")
    H.assertEq(#strip.anims, 1, "one motion")
    local g = strip.anims[1]
    H.assertEq(g.looping, "REPEAT")
    H.assertEq(#g.anims, 1, "a slide alone, no fade animated")
    H.assertEq(g.anims[1].kind, "Translation")
    H.assertTrue(g.anims[1].dy > 0, "up")
    local masked, pulses = 0, 0
    for _, kid in ipairs(strip.kids) do
        pulses = pulses + 1
        if kid.masked then masked = masked + 1 end
        H.assertEq(#kid.anims, 0, "a pulse is not animated on its own")
    end
    H.assertTrue(pulses >= 4, "a column of pulses")
    H.assertEq(masked, pulses, "each under the fixed fade")
end

-- Each switched off in the GPS settings on its own; the size picked there.
function tests.thePulsesOff_theTagStays()
    local WorldPin = Load({ gpsBeaconRise = false })
    WorldPin:Refresh()
    H.assertFalse(WorldPin._up:IsShown(), "no pulses")
    H.assertTrue(WorldPin._up.tag:IsShown(), "the height still under the beacon")
end

function tests.theTagOff_thePulsesStay()
    local WorldPin = Load({ gpsBeaconHeight = false })
    WorldPin:Refresh()
    H.assertTrue(WorldPin._up:IsShown())
    H.assertFalse(WorldPin._up.tag:IsShown())
end

function tests.theBeaconSize_isThePicked()
    local plain = Load()
    plain:Refresh()
    local big = Load({ gpsBeaconScale = 150 })
    big:Refresh()
    local ratio = big._up.scale / plain._up.scale
    H.assertTrue(math.abs(ratio - 1.5) < 0.01, "150% of the size it has by distance: " .. ratio)
end

-- The plates' text in the arrow's color (2026-12-05: white "looks a bit out
-- of place"); a light theme's light fill keeps its own dark text.
function tests.thePlatesText_isTheArrowsColor()
    local WorldPin = Load()
    WorldPin:Refresh()
    local c = WorldPin._up.tag.text.color
    local arrow = { 1, 0.5 + 0.5 * 0.35, 0.08 + 0.92 * 0.35 }   -- the default beacon base, toward white
    for i = 1, 3 do H.assertTrue(math.abs(c[i] - arrow[i]) < 0.01, ("channel %d: %.3f"):format(i, c[i])) end
    local light = Load(nil, true)
    light:Refresh()
    H.assertEq(light._up.tag.text.color[1], 0.1, "a light theme's own text")
end

local pass, fail, failures = H.runSuite("GPSBeaconUp", tests)
return { pass = pass, fail = fail, failures = failures }
