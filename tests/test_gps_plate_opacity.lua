-- Box opacity: the boxes under the GPS arrow (the step's box, the Target
-- buttons, the things to use) and the beacon's caption take the player's
-- opacity for their fill; 100 is the fill as made, at 0 only text and icons show.
local H = require("Harness")

local function Load(db)
    local f = assert(io.open(H.Path("WorldPin.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("local PLATE_ALPHA = 0.96", 1, true))
    local e = assert(src:find("\n-- Its text in the arrow's and the beacon's own color", s, true))
    local set = {}
    local env = setmetatable({
        DB = function() return db end, plates = { "step box", "target button" }, WorldPin = {},
        ns = { SetRoundedRectBorderBgAlpha = function(plate, alpha) set[plate] = alpha end },
    }, { __index = _G })
    local WorldPin = assert(load(src:sub(s, e) .. "\nreturn WorldPin", "=WorldPin.lua plate opacity", "t", env))()
    return WorldPin, set
end

local tests = {}

function tests.asMade_untilThePlayerSetsIt()
    local WorldPin, set = Load({})
    H.assertEq(WorldPin.PlateOpacity(), 100)
    WorldPin.ApplyPlateOpacity()
    H.assertEq(set["step box"], 0.96, "the fill as made")
    H.assertEq(set["target button"], 0.96, "every box alike")
end

function tests.zero_isSeeThrough_halfIsHalf()
    local db = { gpsPlateOpacity = 0 }
    local WorldPin, set = Load(db)
    WorldPin.ApplyPlateOpacity()
    H.assertEq(set["step box"], 0)
    db.gpsPlateOpacity = 50
    WorldPin.ApplyPlateOpacity()
    H.assertEq(set["target button"], 0.48)
end

function tests.aSavedValueOutOfRange_isHeldToIt()
    local db = { gpsPlateOpacity = 250 }
    local WorldPin = Load(db)
    H.assertEq(WorldPin.PlateOpacity(), 100)
    db.gpsPlateOpacity = -5
    H.assertEq(WorldPin.PlateOpacity(), 0)
    db.gpsPlateOpacity = "junk"
    H.assertEq(WorldPin.PlateOpacity(), 100, "not a number: as made")
end

local pass, fail, failures = H.runSuite("GPSPlateOpacity", tests)
return { pass = pass, fail = fail, failures = failures }
