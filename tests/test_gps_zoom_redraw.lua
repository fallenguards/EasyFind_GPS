-- The route on the map is drawn the frame after a zoom (Preview.lua Tick):
-- drawn on a 0.1 s tick, its marks kept the size of the zoom before, and a
-- map addon's jump in zoom showed them many times too large for that tick
-- (2026-12-04: "occasionally having our icons randomly flash really large").
local H = require("Harness")

local tests = {}

function tests.aZoom_isDrawnTheNextFrame_notATickLater()
    local f = assert(io.open(H.Path("Preview.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("local function Tick(_, dt)", 1, true))
    local tick = src:sub(s, assert(src:find("\nend\n", s, true)))
    H.assertTrue(tick:find("local scale = sc and sc.GetCanvasScale and sc:GetCanvasScale()", 1, true) ~= nil, "the zoom read each frame")
    H.assertTrue(tick:find("if since < 0.1 and scale == tickScale then return end", 1, true) ~= nil,
        "the tick waits only while the zoom stands")
    H.assertTrue(tick:find("Draw()", 1, true) ~= nil)
end

local pass, fail, failures = H.runSuite("GPSZoomRedraw", tests)
return { pass = pass, fail = fail, failures = failures }
