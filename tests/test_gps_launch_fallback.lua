-- The launcher and Open with no map page to show.
local H = require("Harness")

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local e = assert(src:find(to, s, true), to)
    return src:sub(s, e - 1)
end

local function Load(tab, db)
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local body = Cut(src, "-- Whether the world map has a GPS page", "-- Rendering, shared by the page and the pop-out")
        .. Cut(src, "-- What Extensions' GPS opens", "-- The ways of travel a route may avoid")
    local seen = { map = false, opens = 0, windows = 0 }
    local env = setmetatable({
        GPS = {}, DB = function() return db end,
        ns = { MapTab = tab, MapSearch = { OpenMap = function()
            seen.map = true
            seen.opens = seen.opens + 1
        end } },
        WorldMapFrame = { IsShown = function() return seen.map end },
    }, { __index = _G })
    assert(load(body, "=GPS.lua launch", "t", env))()
    env.GPS.OpenWindow = function() seen.windows = seen.windows + 1 end
    return env.GPS, seen
end

local function Tab(on, shows)
    local tab = { shown = 0 }
    function tab:IsEnabled() return on end
    function tab:ShowPage()
        if not on then return false end
        self.shown = self.shown + 1
        return shows
    end
    return tab
end

local tests = {}

function tests.noTab_theLauncherOpensTheWindow()
    local GPS, seen = Load({ pendingPages = {}, RegisterPage = function() end }, {})
    H.assertEq(GPS.HasMapPage(), false)
    H.assertEq(GPS.LaunchesWindow(), true)
    H.assertEq(GPS.WantsWindow(), false, "the saved choice is left alone")
    GPS:Launch()
    H.assertEq(seen.windows, 1)
    H.assertEq(seen.opens, 0)
end

function tests.theTabOff_theLauncherOpensTheWindow()
    local tab = Tab(false)
    local GPS, seen = Load(tab, {})
    H.assertEq(GPS.LaunchesWindow(), true)
    GPS:Launch()
    H.assertEq(seen.windows, 1)
    H.assertEq(tab.shown, 0)
end

function tests.theTabOn_theLauncherKeepsThePlayersChoice()
    local tab = Tab(true, true)
    local GPS, seen = Load(tab, {})
    H.assertEq(GPS.LaunchesWindow(), false)
    H.assertEq(GPS:Launch(), true)
    H.assertEq(tab.shown, 1)
    H.assertEq(seen.windows, 0)
    local windowed, seenToo = Load(Tab(true, true), { gpsLaunchWindow = true })
    H.assertEq(windowed.LaunchesWindow(), true)
    windowed:Launch()
    H.assertEq(seenToo.windows, 1)
end

function tests.noTab_openShowsTheMapAlone()
    local GPS, seen = Load(nil, {})
    H.assertEq(GPS:Open(), true)
    H.assertEq(seen.opens, 1)
    H.assertEq(GPS:Open(), true)
    H.assertEq(seen.opens, 1, "an open map is left as it is")
end

function tests.aTabWithNoPanel_keepsItsOwnMapOpen()
    local tab = Tab(true, false)
    local GPS, seen = Load(tab, {})
    H.assertEq(GPS:Open(), false)
    H.assertEq(seen.opens, 0, "the tab opens the map itself")
    H.assertEq(tab.shown, 1)
end

local pass, fail, failures = H.runSuite("GPSLaunchFallback", tests)
return { pass = pass, fail = fail, failures = failures }
