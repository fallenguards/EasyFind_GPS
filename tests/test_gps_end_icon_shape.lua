-- A route's end drawn as the place's own icon takes the shape EasyFind's
-- pins have: square icon art cut round (it sat square beside round pins).
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local tests = {}

function tests.theEndsOwnIconIsPaintedAsAPin()
    local src = Read("Preview.lua")
    H.assertTrue(src:find("marks.destPin = { icon = marks.destIcon, CreateMaskTexture = function() return overlay:CreateMaskTexture() end }", 1, true) ~= nil,
        "the icon as a pin, its mask the overlay's")
    H.assertTrue(src:find("Frames.SetPinIcon(marks.destPin, place.icon, place.displayID ~= nil)", 1, true) ~= nil,
        "through EasyFind's own pin painter")
    H.assertTrue(src:find("ns.Utils.SetIconTexture(mark, place.icon)", 1, true) ~= nil, "plain on an EasyFind without it")
    H.assertTrue(src:find("if marks.destPin.iconBorder then marks.destPin.iconBorder:Hide() end", 1, true) ~= nil,
        "the pin's ring is hidden with its icon: no ring left on the map")
end

local pass, fail, failures = H.runSuite("GPSEndIconShape", tests)
return { pass = pass, fail = fail, failures = failures }
