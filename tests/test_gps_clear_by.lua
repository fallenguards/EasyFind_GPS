-- A cleared route says whose clear it was: the player's own takes what
-- hangs on the route (a quest's creatures under the arrow), the GPS's own
-- at a journey's end leaves it.
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local tests = {}

function tests.aClearNamesThePlayerUnlessTheGPSSaysItsOwn()
    local src = Read("GPS.lua")
    H.assertTrue(src:find('Fire("gps", "routeCleared", opts and opts.auto and "auto" or "player")', 1, true) ~= nil)
end

function tests.theGPSsOwnClearsSaySo()
    local src = Read("GPS.lua")
    local linger = src:match("local function Linger%(%)(.-)\n    end\n")
    H.assertTrue(linger ~= nil and linger:find("GPS:Clear({ auto = true })", 1, true) ~= nil, "a journey's end")
    local old = src:match("function GPS%.DropOldRoute%(%)(.-)\nend\n")
    H.assertTrue(old ~= nil and old:find("GPS:Clear({ stay = true, auto = true })", 1, true) ~= nil, "an old route dropped")
    H.assertTrue(Read("TomTom.lua"):find("GPS:Clear({ auto = true })", 1, true) ~= nil, "TomTom's waypoint gone")
end

function tests.thePlayersClearsPassNoWord()
    H.assertTrue(Read("Preview.lua"):find("ns.GPS:Clear()", 1, true) ~= nil, "the end mark's right-click")
    H.assertTrue(Read("WorldPin.lua"):find("ns.GPS:Clear()", 1, true) ~= nil, "the beacon's menu")
    local _, plain = Read("GPS.lua"):gsub("GPS:Clear%(%)", "")
    H.assertTrue(plain >= 5, "the window's link, menus and the clear action")
end

local pass, fail, failures = H.runSuite("GPSClearBy", tests)
return { pass = pass, fail = fail, failures = failures }
